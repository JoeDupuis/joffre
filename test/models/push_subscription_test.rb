require "test_helper"

class PushSubscriptionTest < ActiveSupport::TestCase
  test "accepts endpoints from known push services" do
    [
      "https://fcm.googleapis.com/fcm/send/abc",
      "https://updates.push.services.mozilla.com/wpush/v2/abc",
      "https://web.push.apple.com/abc",
      "https://wns2-par02p.notify.windows.com/w/?token=abc"
    ].each do |endpoint|
      assert build_subscription(endpoint).valid?, endpoint
    end
  end

  test "rejects endpoints that are not https push services" do
    [
      "http://fcm.googleapis.com/fcm/send/abc",
      "https://example.com/push",
      "https://fcm.googleapis.com.example.com/push",
      "http://localhost:3000/up",
      "not a url"
    ].each do |endpoint|
      assert_not build_subscription(endpoint).valid?, endpoint
    end
  end

  test "is disabled without vapid keys" do
    without_vapid_keys { assert_not PushSubscription.enabled? }
    with_vapid_keys { assert PushSubscription.enabled? }
  end

  test "deliver sends the notification to the push service" do
    subscription = push_subscriptions(:one)

    pushes = with_vapid_keys do
      capture_web_pushes { subscription.deliver(title: "Hi", body: "Your turn", path: "/games/1", tag: "game-1") }
    end

    assert_equal 1, pushes.size
    assert_equal subscription.endpoint, pushes.first[:endpoint]
    message = JSON.parse(pushes.first[:message])
    assert_equal "Hi", message["title"]
    assert_equal "Your turn", message.dig("options", "body")
    assert_equal "/games/1", message.dig("options", "data", "path")
  end

  test "deliver forgets subscriptions the push service says are gone" do
    subscription = push_subscriptions(:one)
    response = Struct.new(:body).new("gone")
    original = WebPush.method(:payload_send)
    WebPush.define_singleton_method(:payload_send) { |**| raise WebPush::ExpiredSubscription.new(response, "fcm.googleapis.com") }

    with_vapid_keys { subscription.deliver(title: "Hi", body: "Your turn", path: "/", tag: "game") }

    assert_not PushSubscription.exists?(subscription.id)
  ensure
    WebPush.define_singleton_method(:payload_send, original)
  end

  test "deliver keeps subscriptions when our own vapid keys are rejected" do
    subscription = push_subscriptions(:one)
    original = WebPush.method(:payload_send)
    WebPush.define_singleton_method(:payload_send) { |**| raise WebPush::Unauthorized.new(Struct.new(:body).new("bad jwt"), "fcm.googleapis.com") }

    assert_raises(WebPush::Unauthorized) do
      with_vapid_keys { subscription.deliver(title: "Hi", body: "Your turn", path: "/", tag: "game") }
    end
    assert PushSubscription.exists?(subscription.id)
  ensure
    WebPush.define_singleton_method(:payload_send, original)
  end

  private

  def build_subscription(endpoint)
    PushSubscription.new(user: users(:one), endpoint:, p256dh_key: "key", auth_key: "auth")
  end
end
