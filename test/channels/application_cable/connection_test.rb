require "test_helper"

class ApplicationCable::ConnectionTest < ActionCable::Connection::TestCase
  class OpenStream
    attr_reader :identifier, :left

    def initialize(identifier)
      @identifier = identifier
    end

    def unsubscribe_from_channel
      @left = true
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

    assert stream.left
    assert_empty @streams
  end

  test "a message to a missing stream is still reported" do
    assert_error_reported(RuntimeError) { command("message") }
  end

  private

  def command(name)
    connection.handle_channel_command("command" => name, "identifier" => "table", "data" => "{}")
  end
end
