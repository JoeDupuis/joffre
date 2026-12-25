require "test_helper"

class ApplePushTest < ActiveSupport::TestCase
  ENDPOINT = "https://api.push.apple.com/3/device/#{"ab" * 32}".freeze
  ALERT = { title: "Friday: your turn", body: "Time to play a card.", path: "/games/1", tag: "game-1" }.freeze

  test "an iPhone needs no keys, but Apple has to be set up" do
    subscription = PushSubscription.new(user: users(:one), endpoint: ENDPOINT)

    assert_not subscription.valid?
    with_apple_push { assert subscription.valid? }
  end

  test "only a device address counts as an iPhone" do
    with_apple_push do
      [ "https://api.push.apple.com/3/device/../x", "https://api.push.apple.com/", "https://web.push.apple.com/#{"ab" * 32}" ].each do |endpoint|
        assert_not PushSubscription.new(user: users(:one), endpoint:).valid?, endpoint
      end
    end
  end

  test "sends the alert to the app, signed with our key" do
    key = OpenSSL::PKey::EC.generate("prime256v1")
    sent = nil

    with_apple_push(key) do
      remember = ->(url, headers, body) { sent = [ url, headers, JSON.parse(body) ] }
      answering(200, seen: remember) { assert subscription.deliver(**ALERT) }
    end

    url, headers, body = sent
    assert_equal ENDPOINT, url
    assert_equal "ca.joffre.app", headers["apns-topic"]
    assert_equal "game-1", headers["apns-collapse-id"]
    assert_equal({ "title" => ALERT[:title], "body" => ALERT[:body] }, body.dig("aps", "alert"))
    assert_equal "/games/1", body["path"]
    claims, header = JWT.decode(headers["authorization"].delete_prefix("bearer "), key, true, algorithm: "ES256")
    assert_equal "TEAM", claims["iss"]
    assert_match(/\AKEY/, header["kid"])
  end

  test "forgets an iPhone that Apple says is gone" do
    [ [ 410, "Unregistered" ], [ 400, "BadDeviceToken" ] ].each do |status, reason|
      with_apple_push do
        phone = subscription
        answering(status, reason) { assert_not phone.deliver(**ALERT) }
        assert_not PushSubscription.exists?(phone.id)
      end
    end
  end

  test "keeps the iPhone when Apple refuses our key" do
    with_apple_push do
      phone = subscription
      answering(403, "InvalidProviderToken") { assert_raises(ApplePush::Refused) { phone.deliver(**ALERT) } }
      assert PushSubscription.exists?(phone.id)
    end
  end

  private

  def subscription
    PushSubscription.create!(user: users(:one), endpoint: ENDPOINT)
  end

  def with_apple_push(key = OpenSSL::PKey::EC.generate("prime256v1"))
    settings = Rails.configuration.x.apple_push
    original = [ settings.signing_key, settings.key_id, settings.team_id ]
    settings.signing_key, settings.key_id, settings.team_id = key.to_pem, "KEY#{SecureRandom.hex(4)}", "TEAM"
    yield
  ensure
    settings.signing_key, settings.key_id, settings.team_id = original
  end

  def answering(status, reason = nil, seen: nil)
    original = ApplePush.method(:post)
    ApplePush.define_singleton_method(:post) do |*request|
      seen&.call(*request)
      Struct.new(:status, :body).new(status, { reason: }.to_json)
    end
    yield
  ensure
    ApplePush.define_singleton_method(:post, original)
  end
end
