require "test_helper"

class ApplicationCable::ConnectionTest < ActionCable::Connection::TestCase
  class OpenStream
    attr_reader :identifier, :times_left

    def initialize(identifier)
      @identifier = identifier
      @times_left = 0
    end

    def unsubscribe_from_channel
      @times_left += 1
    end
  end

  class SlowChannel < ActionCable::Channel::Base
    def subscribed
      defer_subscription_confirmation!
    end
  end

  setup do
    cookies.signed[:session_id] = users(:one).sessions.create!.id
    connect
    @streams = {}
    subscriptions = ActionCable::Connection::Subscriptions.new(connection)
    subscriptions.instance_variable_set(:@subscriptions, @streams)
    connection.instance_variable_set(:@subscriptions, subscriptions)
  end

  test "a suspended player can't connect" do
    Suspension.new(users(:two)).start
    cookies.signed[:session_id] = users(:two).sessions.create!.id
    assert_reject_connection { connect }
  end

  test "leaving a stream that is already gone is not an error" do
    assert_no_error_reported { command("unsubscribe") }
  end

  test "leaving an open stream still closes it" do
    stream = @streams["table"] = OpenStream.new("table")
    command("unsubscribe")

    assert_equal 1, stream.times_left
    assert_empty @streams
  end

  test "messages are handled in the order they were sent" do
    pool = Concurrent::FixedThreadPool.new(4)
    handled = []
    connection.define_singleton_method(:send_async) { |name| pool.post { send(name) } }
    done = Concurrent::CountDownLatch.new(20)
    connection.define_singleton_method(:dispatch_websocket_message) do |message|
      sleep 0.001
      handled << message
      done.count_down
    end

    20.times { |number| connection.receive(number) }

    assert done.wait(5)
    assert_equal 20.times.to_a, handled
  ensure
    pool.shutdown
  end

  test "a message that fails doesn't hold back the next ones" do
    waiting = []
    handled = []
    connection.define_singleton_method(:send_async) { |name| waiting << name }
    connection.define_singleton_method(:dispatch_websocket_message) { |message| message == "bad" ? raise("bad") : handled << message }

    connection.receive("bad")
    connection.receive("good")
    assert_equal 1, waiting.size

    assert_raises(RuntimeError) { connection.send(waiting.shift) }
    connection.send(waiting.shift)

    assert_equal [ "good" ], handled
    assert_empty waiting
  end

  test "a stream opened again can be left again" do
    2.times do
      stream = @streams["table"] = OpenStream.new("table")
      command("unsubscribe")

      assert_equal 1, stream.times_left
    end
  end

  test "asking again for an open stream is confirmed again" do
    assert_equal 2, confirmations_after_asking_again(ActionCable::Channel::Base)
  end

  test "asking again for a stream that is still opening is not confirmed early" do
    assert_equal 0, confirmations_after_asking_again(SlowChannel)
  end

  test "a message to a missing stream is still reported" do
    assert_error_reported(RuntimeError) { command("message") }
  end

  private

  def confirmations_after_asking_again(channel)
    sent = []
    connection.define_singleton_method(:transmit) { |message| sent << message }
    identifier = { channel: channel.name }.to_json
    @streams[identifier] = channel.new(connection, identifier).tap(&:subscribe_to_channel)
    connection.handle_channel_command("command" => "subscribe", "identifier" => identifier)

    sent.count { |message| message[:type] == "confirm_subscription" }
  end

  def command(name)
    connection.handle_channel_command("command" => name, "identifier" => "table", "data" => "{}")
  end
end
