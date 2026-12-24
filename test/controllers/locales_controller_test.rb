require "test_helper"

class LocalesControllerTest < ActionDispatch::IntegrationTest
  setup { @user = users(:one) }

  test "a signed out visitor keeps the language they pick" do
    patch locale_path, params: { locale: "fr" }, headers: { "HTTP_REFERER" => new_registration_url, "Accept-Language" => "en" }

    assert_redirected_to new_registration_url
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
    post registration_path, params: { user: { name: "Test User", email_address: "test@example.com", password: "password123", password_confirmation: "password123" } }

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
      post registration_path, params: { user: { name: "Test User", email_address: "test@example.com", password: "password123", password_confirmation: "password123" } }
    end

    assert_equal "fr", User.find_by!(email_address: "test@example.com").locale
  end

  test "signing out keeps the account language" do
    @user.update!(locale: "fr")
    post session_path, params: { email_address: @user.email_address, password: "password" }
    delete session_path
    follow_redirect!

    assert_select "html[lang=fr]"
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
end
