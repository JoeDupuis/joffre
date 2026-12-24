require "test_helper"

class SignInsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:one)
    @token = SignInLink.issue(@user)
  end

  test "making a link needs the current password" do
    sign_in_as(@user)

    post sign_in_link_path, params: { current_password: "wrong" }
    assert_redirected_to new_sign_in_link_path
    assert SignInLink.find_usable(@token)

    post sign_in_link_path, params: { current_password: "password" }
    follow_redirect!
    assert_select ".qr svg"
    token = css_select("input.link").first["value"].split("token=").last
    assert_equal @user, SignInLink.find_usable(token).user
    assert_nil SignInLink.find_usable(@token)

    get sign_in_link_path
    assert_redirected_to new_sign_in_link_path
  end

  test "someone without a password makes a link soon after signing in" do
    @user.update_columns(password_digest: nil)
    sign_in_as(@user)

    get new_sign_in_link_path
    assert_select "input[type=password]", 0
    post sign_in_link_path
    assert_redirected_to sign_in_link_path

    travel 1.hour
    post sign_in_link_path
    assert_redirected_to new_sign_in_link_path
    assert_match "sign in again", flash[:alert]
  end

  test "opening the link does not use it up" do
    2.times { get sign_in_path(token: @token) }

    assert_response :success
    assert_select "h1", /User One/
    assert_empty @user.sessions
  end

  test "the button signs in once and offers a passkey" do
    post sign_in_path, params: { token: @token, offer_passkey: "1" }
    assert_redirected_to new_passkey_path(offer: 1)
    follow_redirect!
    assert_response :success

    delete session_path
    post sign_in_path, params: { token: @token }
    assert_redirected_to new_session_path
    assert_empty @user.sessions
  end

  test "signs out whoever was using the device" do
    sign_in_as(users(:two))

    post sign_in_path, params: { token: @token }

    assert_not Session.exists?(user: users(:two))
    assert_equal 1, @user.sessions.count
    get edit_account_path
    assert_select "input[value='one@example.com']"
  end

  test "refuses unknown and expired links" do
    get sign_in_path(token: "nope")
    assert_redirected_to new_session_path

    travel SignInLink::LIFETIME + 1.minute
    get sign_in_path(token: @token)
    assert_redirected_to new_session_path
    post sign_in_path, params: { token: @token }
    assert_redirected_to new_session_path
  end

  test "changing the password cancels the link" do
    @user.update!(password: "a new password")

    get sign_in_path(token: @token)
    assert_redirected_to new_session_path
  end

  test "speaks the language of the account" do
    @user.update!(locale: "fr")

    get sign_in_path(token: @token)
    assert_select "h1", "Bonjour, User One !"
    post sign_in_path, params: { token: @token }
    get new_passkey_path
    assert_select "h1", "Activer la connexion par visage ou empreinte ?"
    get edit_account_path
    assert_select ".passkey-panel .title", "Connexion sans mot de passe"
  end
end
