require "application_system_test_case"

class PasskeysTest < ApplicationSystemTestCase
  setup do
    Capybara.app_host = "http://localhost:#{Capybara.current_session.server.port}"
    @user = users(:one)
  end

  teardown do
    page.driver.browser.execute_cdp("Network.clearBrowserCookies")
    Capybara.app_host = nil
  end

  test "a link gets someone started, then a passkey signs them in" do
    with_authenticator do
      visit sign_in_path(token: SignInLink.issue(@user))
      click_button "Sign in", exact: true
      click_on "Yes, turn it on"
      assert_text "Biometric unlock is on."

      execute_script "PublicKeyCredential.isConditionalMediationAvailable = async () => false"
      click_on "Settings"
      click_on "Sign out"
      assert_no_field "email_address"
      click_on "Biometric unlock"
      assert_text "Welcome to Joffre"
      click_on "Settings"
      assert_text "one@example.com"
    end
  end

  test "the sign in page offers a passkey by itself, on a device it hasn't seen" do
    with_authenticator do
      visit sign_in_path(token: SignInLink.issue(@user))
      click_button "Sign in", exact: true
      click_on "Yes, turn it on"
      assert_text "Biometric unlock is on."

      page.driver.browser.execute_cdp("Network.clearBrowserCookies")
      visit new_session_path
      assert_text "Welcome to Joffre"
      assert_equal 2, @user.sessions.count
    end
  end

  test "making a link from the account page" do
    visit password_session_path
    fill_in "email_address", with: @user.email_address
    fill_in "password", with: "password"
    click_on "Sign in", exact: true
    click_on "Settings"
    click_on "Edit account"
    click_on "Sign in on another device"
    fill_in "current_password", with: "password"
    click_on "Get the link"

    assert_text "The link is ready"
    assert_selector ".qr svg"
  end

  test "a refused passkey explains itself and leaves the password" do
    with_authenticator(verified: false) do
      visit new_session_path
      click_on "Biometric unlock"
      assert_text "Try again, or use your email instead."
      assert_field "email_address"
    end
  end

  test "a device that already has a passkey says so" do
    with_authenticator do
      visit sign_in_path(token: SignInLink.issue(@user))
      click_button "Sign in", exact: true
      click_on "Yes, turn it on"
      assert_text "Biometric unlock is on."
      visit new_passkey_path
      click_on "Yes, turn it on"
      assert_text "This device already has a passkey"
    end
  end

  test "setting up a passkey after being signed out leads back to sign in" do
    with_authenticator do
      visit sign_in_path(token: SignInLink.issue(@user))
      click_button "Sign in", exact: true
      assert_text "Turn on biometric unlock?"
      @user.sessions.destroy_all
      click_on "Yes, turn it on"
      assert_field "email_address"
    end
  end

  private

  def with_authenticator(verified: true)
    options = Selenium::WebDriver::VirtualAuthenticatorOptions.new(transport: :internal, resident_key: true, user_verification: true, user_verified: verified)
    authenticator = page.driver.browser.add_virtual_authenticator(options)
    yield
  ensure
    authenticator&.remove!
  end
end
