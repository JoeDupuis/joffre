require "test_helper"

class PasskeySessionsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:one)
    @client = passkey_client
    sign_in_as(@user)
    create_passkey(@client)
    delete session_path
  end

  test "signs in" do
    assert_difference -> { @user.sessions.count }, 1 do
      sign_in_with_passkey(@client, @user)
    end

    assert_response :created
    assert_not_nil @user.passkeys.first.last_used_at
    get edit_account_path
    assert_response :success
  end

  test "goes back to the page that asked for a sign in" do
    get games_path
    sign_in_with_passkey(@client, @user)

    assert_equal games_url, response.parsed_body["location"]
  end

  test "refuses an answer that was already used" do
    credential = sign_in_with_passkey(@client, @user)
    delete session_path

    assert_no_difference -> { Session.count } do
      post passkey_session_path, params: { credential: }, as: :json
      assert_response :unprocessable_entity
      post options_passkey_session_path, as: :json
      post passkey_session_path, params: { credential: }, as: :json
      assert_response :unprocessable_entity
    end
  end

  test "refuses a removed passkey, one without a screen lock and another player's name" do
    users(:two).passkey_handle!

    assert_no_difference -> { Session.count } do
      sign_in_with_passkey(@client, @user, user_verified: false)
      assert_response :unprocessable_entity
      sign_in_with_passkey(@client, users(:two))
      assert_response :unprocessable_entity
      Passkey.destroy_all
      sign_in_with_passkey(@client, @user)
      assert_response :unprocessable_entity
    end
  end

  test "signs in from the Android app and refuses another app" do
    authenticator = @client.send(:authenticator)

    sign_in_with_passkey(WebAuthn::FakeClient.new("android:apk-key-hash:another-app", authenticator:), @user)
    assert_response :unprocessable_entity

    sign_in_with_passkey(WebAuthn::FakeClient.new(AndroidApp.passkey_origins.first, authenticator:), @user)
    assert_response :created
  end

  test "a device with a passkey gets the easy button first" do
    get new_session_path
    assert_select ".button.-large[data-action='passkey#signIn']"
    assert_select "details.email-instead input[type=email]"

    [ "", "1", "someone-elses" ].each do |unknown|
      cookies[:passkey_device] = unknown
      get new_session_path
      assert_select "[data-action='passkey#signIn']", 0
      assert_select "details", 0
      assert_select "input[type=email]"
    end
  end

  test "a passkey removed since no longer gets the easy button" do
    @user.passkeys.destroy_all
    get new_session_path
    assert_select "[data-action='passkey#signIn']", 0
  end

  test "a passkey used from another device doesn't make this one offer it" do
    cookies[:passkey_device] = ""
    sign_in_with_passkey(@client, @user, attachment: "cross-platform")
    assert_response :created
    delete session_path
    get new_session_path
    assert_select "[data-action='passkey#signIn']", 0

    sign_in_with_passkey(@client, @user, attachment: "platform")
    delete session_path
    get new_session_path
    assert_select "[data-action='passkey#signIn']", 1
  end
end
