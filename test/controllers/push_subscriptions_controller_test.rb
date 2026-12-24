require "test_helper"

class PushSubscriptionsControllerTest < ActionDispatch::IntegrationTest
  ENDPOINT = "https://fcm.googleapis.com/fcm/send/new-device".freeze

  test "requires authentication" do
    post push_subscription_url, params: { push_subscription: { endpoint: ENDPOINT, p256dh_key: "key", auth_key: "auth" } }, as: :json

    assert_redirected_to new_session_url
  end

  test "saves the device subscription for the signed in user" do
    sign_in_as(users(:one))

    assert_difference -> { users(:one).push_subscriptions.count }, 1 do
      post push_subscription_url, params: { push_subscription: { endpoint: ENDPOINT, p256dh_key: "key", auth_key: "auth" } }, as: :json
    end

    assert_response :created
  end

  test "moves an existing device subscription to the signed in user" do
    sign_in_as(users(:two))
    subscription = push_subscriptions(:one)

    assert_no_difference "PushSubscription.count" do
      post push_subscription_url, params: { push_subscription: { endpoint: subscription.endpoint, p256dh_key: "new", auth_key: "new" } }, as: :json
    end

    assert_equal users(:two), subscription.reload.user
    assert_equal "new", subscription.p256dh_key
  end

  test "a device that turns alerts on again keeps only the new subscription" do
    sign_in_as(users(:one))
    [ ENDPOINT, "#{ENDPOINT}-moved" ].each do |endpoint|
      post push_subscription_url, params: { push_subscription: { endpoint:, p256dh_key: "key", auth_key: "auth" } }, as: :json
    end

    assert_equal [ "#{ENDPOINT}-moved" ], users(:one).sessions.sole.push_subscriptions.pluck(:endpoint)
  end

  test "rejects endpoints outside known push services" do
    sign_in_as(users(:one))

    assert_no_difference "PushSubscription.count" do
      post push_subscription_url, params: { push_subscription: { endpoint: "https://example.com/hook", p256dh_key: "key", auth_key: "auth" } }, as: :json
    end

    assert_response :unprocessable_entity
  end

  test "removes only the signed in user's subscription" do
    sign_in_as(users(:one))

    delete push_subscription_url, params: { push_subscription: { endpoint: push_subscriptions(:two).endpoint } }, as: :json
    assert PushSubscription.exists?(push_subscriptions(:two).id)

    delete push_subscription_url, params: { push_subscription: { endpoint: push_subscriptions(:one).endpoint } }, as: :json
    assert_response :no_content
    assert_not PushSubscription.exists?(push_subscriptions(:one).id)
  end

  test "signing out stops alerts on that device" do
    sign_in_as(users(:one))
    post push_subscription_url, params: { push_subscription: { endpoint: ENDPOINT, p256dh_key: "key", auth_key: "auth" } }, as: :json

    delete session_url

    assert_not PushSubscription.exists?(endpoint: ENDPOINT)
    assert PushSubscription.exists?(push_subscriptions(:one).id)
  end
end
