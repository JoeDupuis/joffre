require "application_system_test_case"

class AppAlertsTest < ApplicationSystemTestCase
  SUBSCRIPTION = { endpoint: "https://fcm.googleapis.com/fcm/send/phone", p256dh_key: "key", auth_key: "auth" }.freeze

  setup do
    @user = users(:one)
    @user.push_subscriptions.destroy_all
    @user.update!(password: "password")
  end

  teardown { page.driver.browser.execute_cdp("Page.removeScriptToEvaluateOnNewDocument", identifier: @script) if @script }

  test "alerts are turned on and off through the Android app" do
    with_vapid_keys do
      open_settings_in_app(permission: "default", enabled: { permission: "granted", subscription: SUBSCRIPTION })
      click_on "Notify me"

      assert_text "On for this device"
      assert_equal [ SUBSCRIPTION[:endpoint] ], @user.push_subscriptions.reload.pluck(:endpoint)
      assert_equal PushSubscription.vapid.public_key, evaluate_script("window.questions.at(-1).key")

      click_on "Turn off"
      assert_button "Notify me"
      assert_empty @user.push_subscriptions.reload
    end
  end

  test "a phone that already has alerts on is saved again" do
    with_vapid_keys do
      open_settings_in_app(permission: "granted", subscription: SUBSCRIPTION)

      assert_text "On for this device"
      assert_equal [ SUBSCRIPTION[:endpoint] ], @user.push_subscriptions.reload.pluck(:endpoint)
    end
  end

  test "says so when the phone blocks alerts or can't reach the push service" do
    with_vapid_keys do
      open_settings_in_app(permission: "default", enabled: { permission: "denied", subscription: nil })
      click_on "Notify me"
      assert_text "Notifications are blocked for Joffre."

      execute_script "window.answers.enable = { permission: 'granted', subscription: null }; window.answers.state = { permission: 'default', subscription: null }"
      execute_script "document.querySelector('.settings-panel [data-state=off] button').click()"
      assert_text "Turn alerts could not be turned on for this device."
    end
  end

  private

  def open_settings_in_app(permission:, subscription: nil, enabled: nil)
    answers = { state: { permission:, subscription: }, enable: enabled, disable: { permission: "granted", subscription: SUBSCRIPTION } }
    app = <<~JS
      window.answers = #{answers.to_json}
      window.questions = []
      window.joffreApp = new EventTarget()
      window.joffreApp.postMessage = (text) => {
        const message = JSON.parse(text)
        if (message.kind !== "alerts") return
        window.questions.push(message)
        const data = JSON.stringify({ id: message.id, ...window.answers[message.action] })
        setTimeout(() => window.joffreApp.dispatchEvent(new MessageEvent("message", { data })))
      }
    JS
    source = app + Rails.root.join("android/app/src/main/res/raw/page.js").read
    @script = page.driver.browser.execute_cdp("Page.addScriptToEvaluateOnNewDocument", source:)["identifier"]

    visit password_session_path
    fill_in "email_address", with: @user.email_address
    fill_in "password", with: "password"
    click_on "Sign in"
    assert_text "Welcome to Joffre"
    visit settings_path
  end
end
