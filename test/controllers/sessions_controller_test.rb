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

    @user.passkeys.create!(external_id: "mine", public_key: "key")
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
end
