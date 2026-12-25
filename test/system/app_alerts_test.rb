require "application_system_test_case"

class AppAlertsTest < ApplicationSystemTestCase
  SUBSCRIPTION = { endpoint: "https://fcm.googleapis.com/fcm/send/phone", p256dh_key: "key", auth_key: "auth" }.freeze

  setup do
    @user = users(:one)
    @user.push_subscriptions.destroy_all
    @user.update!(password: "password")
  end

  teardown { page.driver.browser.execute_cdp("Page.removeScriptToEvaluateOnNewDocument", identifier: @script) if @script }

  test "the phone is asked by itself right after signing in" do
    with_vapid_keys do
      open_settings_in_app(permission: "default", enabled: { permission: "granted", subscription: SUBSCRIPTION })
      wait_for_enable

      execute_script "sessionStorage.setItem('state', JSON.stringify(#{{ permission: "granted", subscription: SUBSCRIPTION }.to_json}))"
      visit settings_path
      assert_text "On for this device"
      assert_equal [ SUBSCRIPTION[:endpoint] ], @user.push_subscriptions.reload.pluck(:endpoint)
    end
  end

  test "a no to the phone's question is not asked again" do
    with_vapid_keys do
      open_settings_in_app(permission: "default", enabled: { permission: "default", subscription: nil })
      wait_for_enable

      visit games_path
      assert_button "Notify me"
      assert_equal 1, enables
    end
  end

  test "alerts allowed in the phone's settings turn on by themselves" do
    with_vapid_keys do
      open_settings_in_app(permission: "default", enabled: { permission: "denied", subscription: nil })
      wait_for_enable
      click_on "Notify me" if has_button?("Notify me", wait: 1)
      assert_text "Your phone is blocking alerts from Joffre."
      click_on "Open phone settings"
      assert evaluate_script("window.settingsOpened")

      execute_script "window.answers.state = { permission: 'granted', subscription: null }; window.answers.enable = #{{ permission: "granted", subscription: SUBSCRIPTION }.to_json}; document.dispatchEvent(new Event('visibilitychange'))"
      assert_text "On for this device"
      assert_equal [ SUBSCRIPTION[:endpoint] ], @user.push_subscriptions.reload.pluck(:endpoint)
    end
  end

  test "alerts allowed while Joffre stays on screen turn on by themselves" do
    with_vapid_keys do
      open_settings_in_app(permission: "denied")
      assert_text "Your phone is blocking alerts from Joffre."

      execute_script "window.answers.enable = #{{ permission: "granted", subscription: SUBSCRIPTION }.to_json}; window.answers.state = { permission: 'granted', subscription: null }"
      assert_text "On for this device"
      assert_equal [ SUBSCRIPTION[:endpoint] ], @user.push_subscriptions.reload.pluck(:endpoint)
    end
  end

  test "alerts turned off in Joffre stay off" do
    with_vapid_keys do
      open_settings_in_app(permission: "granted", subscription: SUBSCRIPTION)
      click_on "Turn off"
      assert_button "Notify me"

      execute_script "sessionStorage.setItem('state', JSON.stringify({ permission: 'granted', subscription: null }))"
      visit games_path
      assert_button "Notify me"
      assert_equal 0, enables
      assert_empty @user.push_subscriptions.reload
    end
  end

  test "one tap turns alerts on and says so while the phone works" do
    with_vapid_keys do
      open_settings_in_app(permission: "default", enabled: { permission: "default", subscription: nil })
      wait_for_enable
      assert_button "Notify me"
      execute_script "window.hold = true; window.answers.enable = #{{ permission: "granted", subscription: SUBSCRIPTION }.to_json}"
      click_on "Notify me"

      assert_text "Turning on…"
      assert_no_button "Notify me"
      execute_script "document.dispatchEvent(new Event('visibilitychange'))"
      assert_text "Turning on…"
      execute_script "window.held.forEach((answer) => answer())"

      assert_text "On for this device"
      assert_equal [ SUBSCRIPTION[:endpoint] ], @user.push_subscriptions.reload.pluck(:endpoint)
      assert_equal PushSubscription.vapid.public_key, evaluate_script("window.questions.at(-1).key")

      execute_script "window.answers.state = #{{ permission: "granted", subscription: SUBSCRIPTION }.to_json}"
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

  test "alerts blocked in the phone's settings stop the server from sending them" do
    with_vapid_keys do
      open_settings_in_app(permission: "granted", subscription: SUBSCRIPTION)
      assert_text "On for this device"

      execute_script "window.answers.state.permission = 'default'; document.dispatchEvent(new Event('visibilitychange'))"
      assert_button "Notify me"
      assert_empty @user.push_subscriptions.reload
    end
  end

  test "turning off with no connection leaves alerts on" do
    with_vapid_keys do
      open_settings_in_app(permission: "granted", subscription: SUBSCRIPTION)
      assert_text "On for this device"

      execute_script "window.fetch = async () => ({ ok: false }); window.answers.disable = null"
      click_on "Turn off"
      assert_text "On for this device"
      wait_until { evaluate_script("localStorage.getItem('joffre-turn-alerts')") == "on" }
      assert_equal 1, @user.push_subscriptions.reload.size
    end
  end

  test "signing out and back in keeps alerts on" do
    with_vapid_keys do
      open_settings_in_app(permission: "granted", subscription: SUBSCRIPTION)
      assert_text "On for this device"
      execute_script "sessionStorage.setItem('state', JSON.stringify(window.answers.state))"
      click_on "Sign out"
      assert_current_path new_session_path
      assert_empty @user.push_subscriptions.reload

      execute_script "Turbo.cache.clear(); Turbo.visit('#{password_session_path}')"
      assert_field "password"
      fill_in "email_address", with: @user.email_address
      fill_in "password", with: "password"
      click_on "Sign in"
      assert_text "Welcome to Joffre"
      deadline = Time.current + 5
      sleep 0.05 until @user.push_subscriptions.exists? || Time.current > deadline
      assert_equal 1, @user.push_subscriptions.reload.size
    end
  end

  test "a new address from the push service reaches the server" do
    with_vapid_keys do
      open_settings_in_app(permission: "granted", subscription: SUBSCRIPTION)
      assert_text "On for this device"

      execute_script "window.answers.state.subscription.endpoint += '-moved'; window.dispatchEvent(new Event('joffre:alerts'))"
      deadline = Time.current + 5
      sleep 0.05 until @user.push_subscriptions.exists?(endpoint: "#{SUBSCRIPTION[:endpoint]}-moved") || Time.current > deadline
      assert_equal [ "#{SUBSCRIPTION[:endpoint]}-moved" ], @user.push_subscriptions.reload.pluck(:endpoint)
    end
  end

  test "opening a table clears its alerts from the phone" do
    game = games(:playing_game)
    game.players.update_all(seen_move: game.moves.maximum(:number) || 0)
    @user = game.players.first.user
    @user.update!(password: "password")
    open_settings_in_app(permission: "default")

    visit game_path(game)
    assert_selector "#game-stream[connected]", visible: :all
    find(".topbar .hand-number")
    assert_equal [ "game-#{game.id}" ], evaluate_script("window.seen").uniq
  end

  test "says so when the phone blocks alerts or can't reach the push service" do
    with_vapid_keys do
      open_settings_in_app(permission: "default", enabled: { permission: "denied", subscription: nil })
      wait_for_enable
      click_on "Notify me" if has_button?("Notify me", wait: 1)
      assert_text "Your phone is blocking alerts from Joffre."

      execute_script "window.answers.enable = { permission: 'granted', subscription: null }; window.answers.state = { permission: 'default', subscription: null }"
      execute_script "document.querySelector('.settings-panel [data-state=off] button').click()"
      assert_text "Turn alerts could not be turned on for this device."
    end
  end

  test "a browser is asked on the tap that starts a game" do
    with_vapid_keys do
      sign_in
      visit new_game_path
      execute_script <<~JS
        window.asked = 0
        Object.defineProperty(Notification, "permission", { configurable: true, get: () => "default" })
        Notification.requestPermission = async () => { window.asked += 1; return "default" }
      JS
      fill_in "Name", with: "First game"
      assert_equal 0, evaluate_script("window.asked")
      find("form[data-starts-playing] [type=submit]").click

      assert_text "First game"
      assert_equal 1, evaluate_script("window.asked")
    end
  end

  private

  def wait_for_enable
    wait_until { enables == 1 }
  end

  def wait_until
    deadline = Time.current + 5
    sleep 0.05 until yield || Time.current > deadline
    assert yield
  end

  def enables
    evaluate_script("Number(localStorage.getItem('enables'))")
  end

  def sign_in
    visit password_session_path
    fill_in "email_address", with: @user.email_address
    fill_in "password", with: "password"
    click_on "Sign in"
    assert_text "Welcome to Joffre"
  end

  def open_settings_in_app(permission:, subscription: nil, enabled: nil)
    answers = { state: { permission:, subscription: }, enable: enabled, disable: { permission: "granted", subscription: nil } }
    app = <<~JS
      window.answers = #{answers.to_json}
      window.answers.state = JSON.parse(sessionStorage.getItem("state")) || window.answers.state
      window.held = []
      window.questions = []
      window.seen = []
      window.joffreApp = new EventTarget()
      window.joffreApp.postMessage = (text) => {
        const message = JSON.parse(text)
        if (message.kind === "seen") window.seen.push(message.tag)
        if (message.kind === "alert settings") window.settingsOpened = true
        if (message.kind !== "alerts") return
        if (message.action === "enable") localStorage.setItem("enables", Number(localStorage.getItem("enables")) + 1)
        window.questions.push(message)
        const data = JSON.stringify({ id: message.id, ...window.answers[message.action] })
        if (message.action === "enable" && window.answers.enable?.subscription) window.answers.state = window.answers.enable
        const answer = () => window.joffreApp.dispatchEvent(new MessageEvent("message", { data }))
        window.hold && message.action === "enable" ? window.held.push(answer) : setTimeout(answer)
      }
    JS
    source = app + Rails.root.join("android/app/src/main/res/raw/page.js").read
    @script = page.driver.browser.execute_cdp("Page.addScriptToEvaluateOnNewDocument", source:)["identifier"]

    sign_in
    visit settings_path
  end
end
