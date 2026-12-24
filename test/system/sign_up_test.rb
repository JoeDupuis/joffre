require "application_system_test_case"

class SignUpTest < ApplicationSystemTestCase
  test "the bot check appears when moving over from sign in, and again after a mistake" do
    with_turnstile do |tokens|
      open_sign_up
      assert_equal({ "sitekey" => "test-site-key", "language" => "en", "size" => "flexible" }, rendered.last.slice("sitekey", "language", "size"))
      answer "first"
      sign_up(confirmation: "different")
      assert_text "Password confirmation doesn't match"

      wait_for_renders 2
      answer "second"
      sign_up
      assert_text "Welcome to Joffre"
      assert_equal [ "second" ], tokens
    end
  end

  test "signing up early waits for the bot check" do
    with_turnstile do |tokens|
      open_sign_up
      sign_up
      assert_text "Checking that you're not a robot"
      assert_empty tokens

      answer "late"
      assert_text "Welcome to Joffre"
      assert_equal [ "late" ], tokens
    end
  end

  test "a broken bot check explains itself and can be tried again" do
    with_turnstile do
      open_sign_up
      page.execute_script("window.turnstileOptions['error-callback']('300010')")
      assert_text "The robot check didn't load"

      sign_up
      wait_for_renders 2
      answer "retry"
      assert_text "Welcome to Joffre"
    end
  end

  test "the bot check changes language with the page" do
    with_turnstile do |tokens|
      open_sign_up
      click_button "FR"
      assert_selector "h1", text: "Inscription"
      wait_for_renders 2
      assert_equal "fr", rendered.last["language"]

      answer "bonjour"
      sign_up(button: "S’inscrire")
      assert_text "Bienvenue au Joffre"
      assert_equal [ "bonjour" ], tokens
    end
  end

  test "the bot check fits a small phone" do
    with_turnstile do
      page.current_window.resize_to(500, 700)
      visit new_session_path
      page.execute_script("document.documentElement.style.width = '320px'")
      open_sign_up(visit_first: false)
      assert_equal "compact", rendered.last["size"]
    end
  end

  private

  def open_sign_up(visit_first: true)
    visit new_session_path if visit_first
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
    click_on "Sign up"
    assert_selector "h1", text: "Sign up"
    wait_for_renders 1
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

  def sign_up(confirmation: "password123", button: "Sign up")
    fill_in "user[name]", with: "Newcomer"
    fill_in "user[email_address]", with: "newcomer@joffre.test"
    fill_in "user[password]", with: "password123"
    fill_in "user[password_confirmation]", with: confirmation
    click_button button
  end
end
