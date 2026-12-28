require "test_helper"

class SessionsControllerTest < ActionDispatch::IntegrationTest
  setup { @user = User.take }

  test "new" do
    get new_session_path
    assert_response :success
  end

  test "create with valid credentials" do
    post session_path, params: { email_address: @user.email_address, password: "password" }

    assert_redirected_to root_path
    assert cookies[:session_id]
  end

  test "create with invalid credentials" do
    post session_path, params: { email_address: @user.email_address, password: "wrong" }

    assert_redirected_to password_session_path
    assert_nil cookies[:session_id]
  end

  test "a password sign in offers a passkey only to someone without one, on a device that can" do
    params = { email_address: @user.email_address, password: "password", offer_passkey: "1" }
    get games_path
    post session_path, params: params
    assert_redirected_to new_passkey_path(offer: 1)
    follow_redirect!
    assert_select "a.button[href='#{games_url}']"

    get new_passkey_path
    assert_select "a.button[href='#{root_path}']"

    @user.passkeys.create!(external_id: "mine", public_key: "key", host: "www.example.com")
    delete session_path
    post session_path, params: params
    assert_redirected_to root_path
  end

  test "destroy" do
    sign_in_as(User.take)

    delete session_path

    assert_redirected_to new_session_path
    assert_empty cookies[:session_id]
  end

  test "coming back renews the sign in at most once a day, without making it fresh" do
    sign_in_as(@user)
    session = Current.session

    get root_path
    assert_nil session_cookie

    travel 2.days
    get root_path
    assert_match(/expires=/i, session_cookie)
    assert_not session.reload.fresh?

    get root_path
    assert_nil session_cookie

    travel 2.years
    get root_path
    assert_response :success
    assert session_cookie
  end

  test "an older sign in learns right away if it is in the app or a browser" do
    iphone = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_1 like Mac OS X)"
    sign_in_as(@user)
    session = Current.session
    session.update!(user_agent: iphone)

    get root_path, headers: { "User-Agent" => iphone }
    assert_equal iphone, session.reload.user_agent

    cookies["opened_in"] = "app"
    get root_path, headers: { "User-Agent" => iphone }
    assert_equal [ "iPhone app" ], @user.reload.devices

    cookies.delete("opened_in")
    travel 2.days
    get root_path, headers: { "User-Agent" => iphone }
    assert_equal [ "iPhone app" ], @user.reload.devices
  end

  test "signing out on a day the sign in is renewed still signs out" do
    sign_in_as(@user)
    travel 2.days

    delete session_path
    assert_empty cookies[:session_id]

    get root_path
    assert_redirected_to new_session_path
  end

  private

  def session_cookie
    Array(response.headers["Set-Cookie"]).flat_map { |header| header.split("\n") }.find { |cookie| cookie.start_with?("session_id=") }
  end
end
