require "application_system_test_case"

class SignUpTest < ApplicationSystemTestCase
  include ActionMailer::TestHelper

  test "an email address is all it takes to get an account" do
    open_sign_in(bot_check: false)
    ask_for_link
    assert_text "Check your email"

    visit emailed_link
    fill_in "name", with: "Newcomer"
    click_on "Start playing"
    assert_selector ".home-nav"
    assert User.exists?(name: "Newcomer")
  end

  test "the code in the email works too" do
    open_sign_in(bot_check: false)
    ask_for_link
    assert_text "Check your email"

    fill_in "code", with: ActionMailer::Base.deliveries.last.text_part.decoded[/\b\d{6}\b/]
    click_on "Continue"
    fill_in "name", with: "Newcomer"
    click_on "Start playing"
    assert_text "Welcome to Joffre"
    assert User.exists?(name: "Newcomer")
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
      assert_empty tokens

      answer "late"
      assert_text "Check your email"
      assert_equal [ "late" ], tokens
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
      ask_for_link(button: "M’envoyer un lien de connexion")
      assert_text "Vérifiez vos courriels"
      assert_equal [ "bonjour" ], tokens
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

  test "a link opened in the same browser signs in with one tap" do
    visit new_session_path
    fill_in "email_address", with: users(:one).email_address
    click_button "Email me a sign-in link"
    assert_text "Check your email"
    visit emailed_link
    assert_text "Welcome to Joffre"
    assert_equal 1, users(:one).sessions.count
  end

  test "a link opened in another browser can be finished where it started" do
    visit new_session_path
    fill_in "email_address", with: users(:one).email_address
    click_button "Email me a sign-in link"
    assert_text "Check your email"

    code = using_session("mail app") do
      visit emailed_link
      assert_button "Sign in here"
      assert_button "Copy the code"
      find(".big-code").text
    end

    fill_in "code", with: code
    click_on "Continue"
    click_button "Sign in", exact: true
    assert_text "Welcome to Joffre"
  end

  private

  def open_sign_in(visit_first: true, bot_check: true)
    visit password_session_path if visit_first
    page.execute_script(<<~JS)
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
    click_on "Sign in without a password"
    assert_button "Email me a sign-in link"
    wait_for_renders 1 if bot_check
  end

  def emailed_link
    URI(ActionMailer::Base.deliveries.last.text_part.decoded[%r{https?://\S+token=\w+}]).request_uri
  end

  def rendered
    page.evaluate_script("window.rendered")
  end

  def wait_for_renders(count)
    page.document.synchronize(5, errors: [ Capybara::ExpectationNotMet ]) do
      raise Capybara::ExpectationNotMet, "#{rendered.size} of #{count} renders" unless rendered.size == count
    end
  end

  def answer(token)
    page.execute_script("window.turnstileField.value = arguments[0]; window.turnstileOptions.callback(arguments[0])", token)
  end

  def ask_for_link(button: "Email me a sign-in link")
    fill_in "email_address", with: "newcomer@joffre.test"
    click_button button
  end
end
