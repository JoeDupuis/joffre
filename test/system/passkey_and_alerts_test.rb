require "application_system_test_case"

class PasskeyAndAlertsTest < ApplicationSystemTestCase
  PAGE = <<~JS
    const hearers = []
    const subscription = { endpoint: "https://fcm.googleapis.com/fcm/send/first-tap", p256dh_key: "key", auth_key: "auth" }
    const answer = (id, subscription) => hearers.forEach((hear) => hear({ data: JSON.stringify({ id, permission: "granted", subscription }) }))
    window.joffreApp = {
      addEventListener: (_, hear) => hearers.push(hear),
      postMessage: (text) => {
        const { kind, id, action } = JSON.parse(text)
        if (kind !== "alerts") return
        if (action !== "enable") return setTimeout(() => answer(id, null))
        addEventListener("pointerdown", () => answer(id, subscription), { once: true, capture: true })
      }
    }
    const create = navigator.credentials.create.bind(navigator.credentials)
    navigator.credentials.create = async (options) => {
      while (!performance.getEntriesByType("resource").some(({ name, responseEnd }) => name.endsWith("/push_subscription") && responseEnd)) await new Promise((resolve) => setTimeout(resolve, 20))
      return create(options)
    }
  JS

  module AnswersLast
    mattr_accessor :on

    def create
      super
      sleep 0.5 if AnswersLast.on
    end
  end

  setup do
    Capybara.app_host = "http://localhost:#{Capybara.current_session.server.port}"
    ActionController::Base.allow_forgery_protection = true
    PushSubscriptionsController.prepend(AnswersLast)
    AnswersLast.on = true
    @vapid = PushSubscription.vapid.to_h.slice(:public_key, :private_key)
    key = WebPush.generate_key
    PushSubscription.vapid.public_key = key.public_key
    PushSubscription.vapid.private_key = key.private_key
  end

  teardown do
    AnswersLast.on = false
    ActionController::Base.allow_forgery_protection = false
    PushSubscription.vapid.public_key, PushSubscription.vapid.private_key = @vapid.values_at(:public_key, :private_key)
    page.driver.browser.execute_cdp("Page.removeScriptToEvaluateOnNewDocument", identifier: @script) if @script
    page.driver.browser.execute_cdp("Network.clearBrowserCookies")
    Capybara.app_host = nil
  end

  test "the first tap saves the passkey while the phone's alerts are being saved" do
    source = PAGE + Rails.root.join("android/app/src/main/res/raw/page.js").read
    @script = page.driver.browser.execute_cdp("Page.addScriptToEvaluateOnNewDocument", source: "{#{source}}")["identifier"]
    options = Selenium::WebDriver::VirtualAuthenticatorOptions.new(transport: :internal, resident_key: true, user_verification: true, user_verified: true)
    authenticator = page.driver.browser.add_virtual_authenticator(options)
    visit sign_in_path(token: SignInLink.issue(users(:one)))
    click_button "Sign in", exact: true
    click_on "Yes, turn it on"
    assert_text "Biometric unlock is on."
    assert_equal 1, users(:one).push_subscriptions.where("endpoint like '%first-tap'").count
  ensure
    authenticator&.remove!
  end
end
