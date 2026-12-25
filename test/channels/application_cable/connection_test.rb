require "test_helper"

class ApplicationCable::ConnectionTest < ActionCable::Connection::TestCase
  class OpenStream
    attr_reader :identifier, :times_left

    def initialize(identifier, &while_leaving)
      @identifier = identifier
      @while_leaving = while_leaving
      @times_left = 0
    end

    def unsubscribe_from_channel
      @times_left += 1
      @while_leaving&.call if @times_left == 1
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

  test "leaving a stream twice at the same time closes it once" do
    stream = @streams["table"] = OpenStream.new("table") { Thread.new { command("unsubscribe") }.join }

    assert_no_error_reported { command("unsubscribe") }
    assert_equal 1, stream.times_left
    assert_empty @streams
  end

  test "a stream opened again can be left again" do
    2.times do
      stream = @streams["table"] = OpenStream.new("table")
      command("unsubscribe")

      assert_equal 1, stream.times_left
    end
  end

  test "a message to a missing stream is still reported" do
    assert_error_reported(RuntimeError) { command("message") }
  end

  private

  def command(name)
    connection.handle_channel_command("command" => name, "identifier" => "table", "data" => "{}")
  end
end
