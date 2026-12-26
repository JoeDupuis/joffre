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
      turn_on_then_sign_out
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

  test "a device that never used a passkey gets the email only, with no way to a QR code" do
    with_authenticator(verified: false) do
      visit new_session_path
      assert_field "email_address"
      assert_no_button "Biometric unlock"
      assert_no_selector "[data-action='passkey#signIn']", visible: :all
    end
  end

  test "a passkey from another device is asked for from the password page" do
    simulate_passkey_support
    visit password_session_path
    execute_script <<~JS
      navigator.credentials.get = async ({ publicKey }) => { window.asked = publicKey; throw new DOMException("No", "NotAllowedError") }
    JS
    click_on "Use a passkey from another device"
    assert_text "Use your email this time"
    assert_equal [ "hybrid" ], evaluate_script("window.asked.hints")
  end

  test "the button only asks for this device's passkeys, once the page's own offer stopped" do
    with_authenticator do
      turn_on_then_sign_out
      click_on "Sign in with a password"
      assert_field "password"
      execute_script <<~JS
        window.asked = []
        window.busy = false
        PublicKeyCredential.isConditionalMediationAvailable = async () => true
        navigator.credentials.get = ({ mediation, signal, publicKey }) => new Promise((_, reject) => {
          window.asked.push([ mediation || "button", window.busy, new Uint8Array(publicKey.challenge).join(), (publicKey.allowCredentials || []).map(({ transports }) => transports.join()) ])
          if (mediation !== "conditional") return setTimeout(() => reject(new DOMException("No", "NotAllowedError")), 800)
          window.busy = true
          signal.addEventListener("abort", () => setTimeout(() => { window.busy = false; reject(new DOMException("Stopped", "AbortError")) }, 200))
        })
      JS
      click_on "Sign in without a password"
      assert_eventually { evaluate_script("window.asked.length") == 1 }
      click_on "Biometric unlock"
      assert_text "Use your email this time"

      offer, button = evaluate_script("window.asked")
      assert_equal [ "conditional", false, [] ], offer.values_at(0, 1, 3)
      assert_equal [ "button", false, [ "internal" ] ], button.values_at(0, 1, 3)
      assert_equal offer[2], button[2]
      assert_equal 0, ErrorReport.count
    end
  end

  test "a phone browser that can't do it goes straight to the email" do
    as_iphone do
      assert_no_biometric_unlock
    end
  end

  test "so does a browser inside another app, whatever it claims" do
    with_authenticator do
      as_iphone(" [FBAN/MessengerForiOS;FBAV/500.0]") do
        assert_no_biometric_unlock
      end
    end
  end

  test "on a device that used it before, a failure opens the email form and the button isn't offered again" do
    with_authenticator do
      turn_on_then_sign_out
      execute_script "navigator.credentials.get = async () => { throw new DOMException('Operation failed', 'NotAllowedError') }"
      click_on "Biometric unlock"
      assert_text "Use your email this time"
      assert_eventually { ErrorReport.where(error_class: "Passkey failed", message: "NotAllowedError: Operation failed").one? }
      assert_equal "email_address", evaluate_script("document.activeElement.name")
      fill_in "email_address", with: @user.email_address
      assert_eventually { page.driver.browser.manage.all_cookies.none? { |cookie| cookie[:name] == "passkey_device" } }

      page.refresh
      assert_field "email_address"
      assert_no_button "Biometric unlock"
    end
  end

  test "on a device that used it before, a browser that can't anymore opens the email form" do
    with_authenticator do
      turn_on_then_sign_out
      as_iphone(" [FBAN/MessengerForiOS;FBAV/500.0]") do
        visit new_session_path
        assert_text "open Joffre in Safari or Chrome"
        assert_field "email_address"
        assert_no_button "Biometric unlock"
      end
    end
  end

  test "a browser inside an Android app offers to open the real one" do
    visit new_session_path
    assert_no_link "Open in Joffre or your browser"

    with_user_agent("Mozilla/5.0 (Linux; Android 16; Pixel 9; wv) AppleWebKit/537.36 (KHTML, like Gecko) Version/4.0 Chrome/158.0.0.0 Mobile Safari/537.36") do
      visit new_session_path
      assert_link "Open in Joffre or your browser"
      visit sign_in_path(token: SignInLink.issue(@user))
      assert_link "Open in Joffre or your browser"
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

  def turn_on_then_sign_out
    visit sign_in_path(token: SignInLink.issue(@user))
    click_button "Sign in", exact: true
    click_on "Yes, turn it on"
    assert_text "Biometric unlock is on."
    execute_script "PublicKeyCredential.isConditionalMediationAvailable = async () => false"
    click_on "Settings"
    click_on "Sign out"
    assert_no_field "email_address"
  end

  def assert_no_biometric_unlock
    visit new_session_path
    assert_field "email_address"
    assert_no_text "Biometric unlock"

    visit sign_in_path(token: SignInLink.issue(@user))
    assert_text "open this link in Safari or Chrome"
    click_button "Sign in", exact: true
    assert_text "Welcome to Joffre"
  end

  def as_iphone(inside = "", &)
    with_user_agent("Mozilla/5.0 (iPhone; CPU iPhone OS 19_0 like Mac OS X) AppleWebKit/605.1.15 Mobile/15E148#{inside}", &)
  end

  def with_user_agent(agent)
    own = evaluate_script("navigator.userAgent")
    page.driver.browser.execute_cdp("Network.setUserAgentOverride", userAgent: agent)
    yield
  ensure
    page.driver.browser.execute_cdp("Network.setUserAgentOverride", userAgent: own)
  end

  def assert_eventually(seconds = 5)
    deadline = seconds.seconds.from_now
    sleep 0.05 until (done = yield) || Time.current > deadline
    assert done, "It did not happen within #{seconds} seconds"
  end

  def with_authenticator(verified: true)
    simulate_passkey_support(platform: verified)
    options = Selenium::WebDriver::VirtualAuthenticatorOptions.new(transport: :internal, resident_key: true, user_verification: true, user_verified: verified)
    authenticator = page.driver.browser.add_virtual_authenticator(options)
    yield
  ensure
    authenticator&.remove!
  end
end
