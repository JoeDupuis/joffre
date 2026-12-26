require "test_helper"

class LocalesControllerTest < ActionDispatch::IntegrationTest
  QUEBEC = { "CF-IPCountry" => "CA", "CF-Region-Code" => "QC" }

  setup { @user = users(:one) }

  test "a signed out visitor keeps the language they pick" do
    patch locale_path, params: { locale: "fr" }, headers: { "HTTP_REFERER" => new_password_url, "Accept-Language" => "en" }

    assert_redirected_to new_password_url
    get new_session_path, headers: { "Accept-Language" => "en" }
    assert_select "html[lang=fr]"
  end

  test "a signed out visitor cannot pick an unavailable language" do
    patch locale_path, params: { locale: "de" }, headers: { "HTTP_REFERER" => new_session_url }

    assert_redirected_to new_session_url
    assert_equal "Your language could not be changed.", flash[:alert]
    assert_predicate cookies[:locale], :blank?
  end

  test "a language picked before signing up is saved on the new account" do
    patch locale_path, params: { locale: "fr" }
    sign_up

    assert_equal "fr", User.find_by!(email_address: "test@example.com").locale
  end

  test "a language picked just before signing in replaces the saved one" do
    @user.update!(locale: "en")

    patch locale_path, params: { locale: "fr" }
    post session_path, params: { email_address: @user.email_address, password: "password" }

    assert_equal "fr", @user.reload.locale
  end

  test "a language left on the device by someone else does not replace the saved one" do
    @user.update!(locale: "en")
    sign_in_as(users(:two))
    patch locale_path, params: { locale: "fr" }
    delete session_path
    post session_path, params: { email_address: @user.email_address, password: "password" }

    assert_equal "en", @user.reload.locale
  end

  test "a language left on the device is not saved on an account without one" do
    sign_in_as(users(:two))
    patch locale_path, params: { locale: "fr" }
    delete session_path
    post session_path, params: { email_address: @user.email_address, password: "password" }

    assert_nil @user.reload.locale
  end

  test "an old pick on the sign in page does not replace the saved language" do
    @user.update!(locale: "en")
    patch locale_path, params: { locale: "fr" }

    travel 11.minutes do
      post session_path, params: { email_address: @user.email_address, password: "password" }
    end

    assert_equal "en", @user.reload.locale
  end

  test "signing up long after picking a language still saves it" do
    patch locale_path, params: { locale: "fr" }

    travel 11.minutes do
      sign_up
    end

    assert_equal "fr", User.find_by!(email_address: "test@example.com").locale
  end

  test "signing up from Quebec saves French on the new account" do
    sign_up(headers: QUEBEC)

    assert_equal "fr", User.find_by!(email_address: "test@example.com").locale
  end

  test "signing up with a French phone outside Quebec saves French on the new account" do
    sign_up(headers: { "Accept-Language" => "fr-FR,fr;q=0.9,en;q=0.8", "CF-IPCountry" => "CA", "CF-Region-Code" => "NB" })

    assert_equal "fr", User.find_by!(email_address: "test@example.com").notification_locale.to_s
    assert_equal "fr", User.find_by!(email_address: "test@example.com").locale
  end

  test "signing up while someone else is signed in doesn't take their language" do
    @user.update!(locale: "fr")
    token = emailed_sign_in_token("test@example.com")
    sign_in_as(@user)
    post sign_in_path, params: { token:, name: "Test User" }, headers: { "Accept-Language" => "en" }

    assert_equal "en", User.find_by!(email_address: "test@example.com").locale
  end

  test "English picked before signing up from Quebec is saved on the new account" do
    patch locale_path, params: { locale: "en" }, headers: QUEBEC
    sign_up(headers: QUEBEC)

    assert_equal "en", User.find_by!(email_address: "test@example.com").locale
  end

  test "signing out keeps the account language" do
    @user.update!(locale: "fr")
    post session_path, params: { email_address: @user.email_address, password: "password" }
    delete session_path
    follow_redirect!

    assert_select "html[lang=fr]"
  end

  test "signing out in Quebec keeps the language that was on screen" do
    sign_in_as(@user)
    delete session_path, headers: { "Accept-Language" => "en", **QUEBEC }
    get new_session_path, headers: { "Accept-Language" => "en", **QUEBEC }

    assert_select "html[lang=en]"
  end

  test "update saves the locale and redirects back" do
    sign_in_as(@user)

    patch locale_path, params: { locale: "fr" }, headers: { "HTTP_REFERER" => games_url }

    assert_redirected_to games_url
    assert_equal "fr", @user.reload.locale
    assert_nil flash[:notice]
    assert_nil flash[:alert]
  end

  test "update redirects to root without a referer" do
    @user.update!(locale: "fr")
    sign_in_as(@user)

    patch locale_path, params: { locale: "en" }

    assert_redirected_to root_path
    assert_equal "en", @user.reload.locale
  end

  test "update rejects an unavailable locale" do
    sign_in_as(@user)

    patch locale_path, params: { locale: "de" }, headers: { "HTTP_REFERER" => games_url }

    assert_redirected_to games_url
    assert_equal "Your language could not be changed.", flash[:alert]
    assert_nil @user.reload.locale
  end

  test "update rejects a missing locale without clearing the saved one" do
    @user.update!(locale: "fr")
    sign_in_as(@user)

    patch locale_path, headers: { "HTTP_REFERER" => games_url }

    assert_redirected_to games_url
    assert_equal "Impossible de changer la langue.", flash[:alert]
    assert_equal "fr", @user.reload.locale
  end

  private

  def sign_up(headers: {})
    post sign_in_path, params: { token: emailed_sign_in_token("test@example.com"), name: "Test User" }, headers:
  end
end
