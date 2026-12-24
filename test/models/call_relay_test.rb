require "test_helper"

class CallRelayTest < ActiveSupport::TestCase
  Answer = Struct.new(:code, :body)

  test "calls connect directly when no relay is set up" do
    assert_equal CallRelay::DIRECT_ONLY, CallRelay.ice_servers
  end

  test "hands out the relay without the ports browsers block" do
    body = { iceServers: [ { urls: %w[ stun:stun.cloudflare.com:3478 stun:stun.cloudflare.com:53 ] }, { urls: %w[ turn:turn.cloudflare.com:3478?transport=udp turn:turn.cloudflare.com:53?transport=udp ], username: "name", credential: "secret" } ] }

    servers = with_relay(Answer.new("201", body.to_json)) { CallRelay.ice_servers }

    assert_equal [
      { "urls" => [ "stun:stun.cloudflare.com:3478" ] },
      { "username" => "name", "credential" => "secret", "urls" => [ "turn:turn.cloudflare.com:3478?transport=udp" ] }
    ], servers
  end

  test "calls still connect directly when the relay is down" do
    assert_error_reported(CallRelay::Unavailable) do
      assert_equal CallRelay::DIRECT_ONLY, with_relay(Answer.new("500", "")) { CallRelay.ice_servers }
    end
    assert_equal CallRelay::DIRECT_ONLY, with_relay(Net::OpenTimeout.new) { CallRelay.ice_servers }
  end

  private

  def with_relay(answer)
    settings = Rails.configuration.x.turn
    settings.key_id = "key"
    settings.api_token = "token"
    original = CallRelay.method(:ask)
    CallRelay.define_singleton_method(:ask) { answer.is_a?(Exception) ? raise(answer) : answer }
    yield
  ensure
    settings.key_id = settings.api_token = nil
    CallRelay.define_singleton_method(:ask, original)
  end
end
