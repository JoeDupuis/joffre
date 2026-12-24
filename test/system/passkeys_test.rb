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
      click_on "Sign in"
      click_on "Set it up on this device"
      assert_text "All set. Next time, sign in without a password."

      click_on "Settings"
      click_on "Sign out"
      assert_no_field "email_address"
      click_on "Sign in without a password"
      assert_text "Welcome to Joffre"
      click_on "Settings"
      assert_text "one@example.com"
    end
  end

  test "making a link from the account page" do
    visit new_session_path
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
      click_on "Sign in without a password"
      assert_text "Try again, or use your email and password."
      assert_field "email_address"
    end
  end

  test "a device that already has a passkey says so" do
    with_authenticator do
      visit sign_in_path(token: SignInLink.issue(@user))
      click_on "Sign in"
      click_on "Set it up on this device"
      assert_text "All set."
      visit new_passkey_path
      click_on "Set it up on this device"
      assert_text "This device already has a passkey"
    end
  end

  test "setting up a passkey after being signed out leads back to sign in" do
    with_authenticator do
      visit sign_in_path(token: SignInLink.issue(@user))
      click_on "Sign in"
      assert_text "Sign in easily next time"
      @user.sessions.destroy_all
      click_on "Set it up on this device"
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
