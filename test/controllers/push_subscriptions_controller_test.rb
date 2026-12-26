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

  test "alerts follow the phone's language when the account has none" do
    sign_in_as(users(:two))
    subscribe("fr-CA,fr;q=0.9,en;q=0.8")

    assert_nil users(:two).reload.locale
    assert_equal "fr", PushSubscription.find_by!(endpoint: ENDPOINT).language.to_s
  end

  test "a saved language wins over the phone's for alerts" do
    users(:two).update!(locale: "en")
    sign_in_as(users(:two))
    subscribe("fr-CA")

    assert_equal "en", PushSubscription.find_by!(endpoint: ENDPOINT).language.to_s
  end

  test "alerts don't take the language someone else left on a shared device" do
    sign_in_as(users(:one))
    patch locale_path, params: { locale: "fr" }
    subscribe("en")
    delete session_url
    sign_in_as(users(:two))
    subscribe("en")

    assert_equal "en", PushSubscription.find_by!(endpoint: ENDPOINT).language.to_s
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

  private

  def subscribe(language)
    post push_subscription_url, params: { push_subscription: { endpoint: ENDPOINT, p256dh_key: "key", auth_key: "auth" } }, headers: { "Accept-Language" => language }, as: :json
  end
end
