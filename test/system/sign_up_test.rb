require "application_system_test_case"

class SignUpTest < ApplicationSystemTestCase
  include ActionMailer::TestHelper

  LONGEST_INTRO = 15
  FAKE_TURNSTILE = <<~JS
    window.rendered = []
    window.turnstile = {
      render(element, options) {
        window.rendered.push({ sitekey: options.sitekey, language: options.language, size: options.size })
        window.turnstileOptions = options
        window.turnstileField = document.createElement("input")
        window.turnstileField.type = "hidden"
        window.turnstileField.name = options["response-field-name"]
        element.append(window.turnstileField)
        return "widget"
      },
      remove() {}
    }
  JS

  test "an email address is all it takes to get an account" do
    open_sign_in(bot_check: false)
    ask_for_link
    assert_text "Check your email"
    assert_text "Look in your junk mail"
    assert_text "no-reply@joffre.ca"

    type_emailed_code
    fill_in "name", with: "Newcomer"
    click_on "Start playing"
    assert_selector ".home-nav"
    assert User.exists?(name: "Newcomer")
  end

  test "a mistyped address is questioned before anything is sent" do
    with_turnstile do |tokens|
      open_sign_in
      answer "ready"
      fill_in "email_address", with: "newcomer@hotmial.com"
      click_button "Continue with email"
      assert_text "Did you mean newcomer@hotmail.com?"
      assert_empty tokens

      click_button "Yes, use this address"
      assert_text "We sent an email to newcomer@hotmail.com"
      assert_text "safe senders"
      assert_equal [ "ready" ], tokens
    end
  end

  test "an unusual address can be kept" do
    with_turnstile do |tokens|
      open_sign_in
      fill_in "email_address", with: "newcomer@gmaik.com"
      click_button "Continue with email"
      click_button "No, keep mine"
      assert_text "Checking that you're not a robot"
      answer "kept"
      assert_text "We sent an email to newcomer@gmaik.com"
      assert_equal [ "kept" ], tokens
    end
  end

  test "only addresses that look mistyped are questioned" do
    visit new_session_path
    expected = {
      "a@hoail.fr" => "a@hotmail.fr", "A.B@gmial.com" => "a.b@gmail.com", "a@gmail.con" => "a@gmail.com", "a@gmail.co" => "a@gmail.com",
      "a@hotmail.co" => "a@hotmail.com", "a@outlok.com" => "a@outlook.com", "a@yaho.ca" => "a@yahoo.ca", "a@videotron.com" => "a@videotron.ca", "a@sympatco.ca" => "a@sympatico.ca", "a@cogco.ca" => "a@cogeco.ca",
      "a@gmail.com" => nil, "a@hotmail.ca" => nil, "a@hotmail.be" => nil, "a@yahoo.co.uk" => nil, "a@hey.com" => nil, "a@mail.com" => nil,
      "a@ymail.com" => nil, "a@foxmail.com" => nil, "a@hanmail.net" => nil, "a@cloud.com" => nil, "a@jotmail.com" => "a@hotmail.com", "a@live.ca" => nil, "a@bell.net" => nil, "a@example.com" => nil, "a@joffre.ca" => nil, "a@gmail" => nil, "" => nil
    }
    found = evaluate_async_script("import('email_typo').then(({ suggestedAddress }) => arguments[1](arguments[0].map((address) => suggestedAddress(address))))", expected.keys)
    assert_equal expected, expected.keys.zip(found).to_h
  end

  test "typing the code is the last step with an account" do
    ask_for_user_one
    type_emailed_code
    assert_text "Welcome to Joffre"
    assert_equal 1, users(:one).sessions.count
  end

  test "the bot check appears again after a mistake" do
    with_turnstile({ success: false }) do |tokens|
      open_sign_in
      assert_equal({ "sitekey" => "test-site-key", "language" => "en", "size" => "flexible" }, rendered.last.slice("sitekey", "language", "size"))
      answer "first"
      ask_for_link
      assert_text "We couldn't confirm that you're not a robot"
      wait_for_renders 2
      assert_equal [ "first" ], tokens
    end
  end

  test "asking early waits for the bot check" do
    with_turnstile do |tokens|
      open_sign_in
      ask_for_link
      assert_text "Checking that you're not a robot"
      assert_no_field "email_address"
      assert_no_button "Continue with email"
      assert_empty tokens

      answer "late"
      assert_text "Check your email"
      assert_equal [ "late" ], tokens
    end
  end

  test "a bot check that needs a tap takes the place of the form" do
    with_turnstile do |tokens|
      open_sign_in
      ask_for_link
      assert_text "Checking that you're not a robot"

      page.execute_script("window.turnstileOptions['before-interactive-callback']()")
      assert_text "One more step: confirm that you're not a robot"
      assert_no_text "Checking that you're not a robot"
      assert_no_field "email_address"

      page.execute_script("window.turnstileOptions['after-interactive-callback']()")
      assert_text "Checking that you're not a robot"
      answer "tapped"
      assert_text "Check your email"
      assert_equal [ "tapped" ], tokens
    end
  end

  test "the form comes back when the bot check breaks while waiting" do
    with_turnstile do
      open_sign_in
      ask_for_link
      assert_no_field "email_address"

      page.execute_script("window.turnstileOptions['error-callback']('300010')")
      assert_text "The robot check didn't load"
      assert_field "email_address", with: "newcomer@joffre.test"
      assert_button "Continue with email"
    end
  end

  test "the form comes back when sending it fails" do
    with_turnstile do
      open_sign_in
      ask_for_link
      assert_no_field "email_address"

      page.execute_script("document.addEventListener('turbo:before-fetch-request', (event) => { event.detail.url.host = 'localhost:1' }, { once: true })")
      answer "lost"
      assert_field "email_address", with: "newcomer@joffre.test"
      wait_for_renders 2
    end
  end

  test "a broken bot check explains itself and can be tried again" do
    with_turnstile do
      open_sign_in
      page.execute_script("window.turnstileOptions['error-callback']('300010')")
      assert_text "The robot check didn't load"

      ask_for_link
      wait_for_renders 2
      answer "retry"
      assert_text "Check your email"
    end
  end

  test "the bot check changes language with the page" do
    with_turnstile do |tokens|
      open_sign_in
      click_button "FR"
      assert_selector "h1", text: "Connexion"
      wait_for_renders 2
      assert_equal "fr", rendered.last["language"]

      answer "bonjour"
      ask_for_link(button: "Continuer par courriel")
      assert_text "Vérifiez vos courriels"
      assert_equal [ "bonjour" ], tokens
    end
  end

  test "the bot check lets the cards open first, unless someone starts typing" do
    Feature.named("christmas_presents").switch(true)

    with_turnstile do
      with_early_turnstile do
        visit new_session_path
        assert_selector ".gift-wrap", count: 4, visible: :all
        assert_empty rendered
        assert_selector ".hero.-rested", wait: 12
        wait_for_renders 1

        execute_script("sessionStorage.clear()")
        visit new_session_path
        assert_selector ".gift-wrap", count: 4, visible: :all
        assert_empty rendered
        fill_in "email_address", with: "n"
        wait_for_renders 1
        assert_no_selector ".hero.-rested"
      end
    end
  end

  test "the bot check stays out of the way while someone plays with the cards" do
    with_turnstile do
      with_early_turnstile do
        visit new_session_path
        assert_selector ".hero.-rested", wait: 12
        execute_script("document.querySelector('.slot[data-suit=red] .mover').dispatchEvent(new PointerEvent('pointerdown', { bubbles: true, pointerId: 9, button: 1 }))")
        sleep 4
        assert_empty rendered

        fill_in "email_address", with: "n"
        wait_for_renders 1
      end
    end
  end

  test "an expired bot check is only renewed for someone signing in" do
    with_turnstile do |tokens|
      open_sign_in
      answer "old"
      page.execute_script("window.turnstileOptions['expired-callback']()")
      sleep 0.5
      assert_equal 1, rendered.size

      ask_for_link
      assert_text "Checking that you're not a robot"
      assert_equal 2, rendered.size
      answer "new"
      assert_text "Check your email"
      assert_equal [ "new" ], tokens
    end
  end

  test "the bot check fits a small phone" do
    with_turnstile do
      page.current_window.resize_to(500, 700)
      visit password_session_path
      page.execute_script("document.documentElement.style.width = '320px'")
      open_sign_in(visit_first: false)
      assert_equal "compact", rendered.last["size"]
    end
  ensure
    page.current_window.resize_to(1400, 1400)
  end

  test "in the Android app, the emailed link signs in with one tap" do
    in_android_app do
      ask_for_user_one
      visit emailed_link
      assert_text "Welcome to Joffre"
      assert_equal 1, users(:one).sessions.count
    end
  end

  test "an app's link opened somewhere else shows the code to type in the app" do
    in_android_app do
      ask_for_user_one
      assert_text "If the button opens somewhere else"

      code = using_session("computer") do
        visit emailed_link
        assert_button "Sign in here"
        assert_button "Copy the code"
        find(".big-code").text
      end

      fill_in "code", with: code
      click_on "Continue"
      assert_text "Welcome to Joffre"
    end
  end

  test "the iPhone app gets a link and a code once it can open links" do
    in_iphone_app("window.joffreAlerts = { openSettings() {} }") do
      perform_enqueued_jobs { ask_for_user_one }
      assert_text "Tap the button in it, or type its code here."
      assert_match(/token=/, ActionMailer::Base.deliveries.last.text_part.decoded)
      type_emailed_code
      assert_text "Welcome to Joffre"
    end
  end

  test "an older iPhone app gets only a code" do
    in_iphone_app("window.joffreAlerts = {}") do
      perform_enqueued_jobs { ask_for_user_one }
      assert_text "Type the code from it here."
      assert_no_match(/token=/, ActionMailer::Base.deliveries.last.text_part.decoded)
    end
  end

  private

  def in_iphone_app(alerts)
    browser = page.driver.browser
    source = "window.webkit = { messageHandlers: { joffreApp: { postMessage() {} } } }; #{alerts}"
    script = browser.execute_cdp("Page.addScriptToEvaluateOnNewDocument", source:)
    yield
  ensure
    browser.execute_cdp("Page.removeScriptToEvaluateOnNewDocument", identifier: script["identifier"]) if script
  end

  def in_android_app
    browser = page.driver.browser
    own = evaluate_script("navigator.userAgent")
    browser.execute_cdp("Network.setUserAgentOverride", userAgent: "Mozilla/5.0 (Linux; Android 16; Pixel 9; wv) AppleWebKit/537.36 (KHTML, like Gecko) Version/4.0 Chrome/158.0.0.0 Mobile Safari/537.36")
    script = browser.execute_cdp("Page.addScriptToEvaluateOnNewDocument", source: "window.joffreApp = { postMessage() {} }")
    yield
  ensure
    browser.execute_cdp("Page.removeScriptToEvaluateOnNewDocument", identifier: script["identifier"]) if script
    browser.execute_cdp("Network.setUserAgentOverride", userAgent: own)
  end

  def ask_for_user_one
    visit new_session_path
    fill_in "email_address", with: users(:one).email_address
    click_button "Continue with email"
    assert_text "Check your email"
  end

  def type_emailed_code
    fill_in "code", with: ActionMailer::Base.deliveries.last.text_part.decoded[/\b\d{6}\b/]
    click_on "Continue"
  end

  def open_sign_in(visit_first: true, bot_check: true)
    visit password_session_path if visit_first
    page.execute_script(FAKE_TURNSTILE)
    click_on "Sign in without a password"
    assert_button "Continue with email"
    wait_for_renders 1 if bot_check
  end

  def with_early_turnstile
    browser = page.driver.browser
    script = browser.execute_cdp("Page.addScriptToEvaluateOnNewDocument", source: FAKE_TURNSTILE)
    yield
  ensure
    browser.execute_cdp("Page.removeScriptToEvaluateOnNewDocument", identifier: script["identifier"]) if script
  end

  def emailed_link
    URI(ActionMailer::Base.deliveries.last.text_part.decoded[%r{https?://\S+token=\w+}]).request_uri
  end

  def rendered
    page.evaluate_script("window.rendered")
  end

  def wait_for_renders(count)
    page.document.synchronize(LONGEST_INTRO, errors: [ Capybara::ExpectationNotMet ]) do
      raise Capybara::ExpectationNotMet, "#{rendered.size} of #{count} renders" unless rendered.size == count
    end
  end

  def answer(token)
    page.execute_script("window.turnstileField.value = arguments[0]; window.turnstileOptions.callback(arguments[0])", token)
  end

  def ask_for_link(button: "Continue with email")
    fill_in "email_address", with: "newcomer@joffre.test"
    click_button button
  end
end
