require "test_helper"

class SignInRequestsControllerTest < ActionDispatch::IntegrationTest
  include ActionMailer::TestHelper

  setup { @user = users(:one) }

  test "emails a link that signs in to an account" do
    perform_enqueued_jobs { ask_from_app(" ONE@example.com ") }
    assert_redirected_to sign_in_request_path
    follow_redirect!
    assert_select "strong", "one@example.com"

    get emailed_link
    assert_select "h1", /User One/
    assert_no_difference -> { User.count } do
      post sign_in_path, params: { token: emailed_token }
    end
    assert_redirected_to root_path
    assert_equal 1, @user.sessions.count

    delete session_path
    get emailed_link
    assert_redirected_to new_session_path
  end

  test "the page says the same whether or not there is an account" do
    pages = [ @user.email_address, "nobody@example.com" ].map do |address|
      ask_for_link(address)
      follow_redirect!
      css_select("main").to_s.gsub(address, "").gsub(/value="[^"]*"/, "")
    end

    assert_equal pages.first, pages.last
  end

  test "a new address becomes an account once the link is used and a name given" do
    assert_no_difference -> { User.count } do
      perform_enqueued_jobs { ask_from_app("new@example.com") }
      get emailed_link
      assert_select "input[name=name]"
      post sign_in_path, params: { token: emailed_token, name: " " }
      assert_response :unprocessable_entity
      assert_select ".error-display li"
    end

    assert_difference -> { User.count }, 1 do
      post sign_in_path, params: { token: emailed_token, name: "Newcomer" }
    end
    newcomer = User.find_by!(email_address: "new@example.com")
    assert_equal "Newcomer", newcomer.name
    assert_not newcomer.password_digest?

    delete session_path
    post session_path, params: { email_address: "new@example.com", password: "" }
    assert_redirected_to password_session_path
  end

  test "using one link cancels the others sent to that address, and only those" do
    given = SignInLink.issue(@user)
    first = second = nil
    perform_enqueued_jobs { ask_from_app(@user.email_address) }
    first = emailed_token
    perform_enqueued_jobs { ask_from_app(@user.email_address) }
    second = emailed_token

    post sign_in_path, params: { token: first }

    assert_nil SignInLink.find_usable(second)
    assert SignInLink.find_usable(given)
  end

  test "an emailed link runs out sooner than one given by hand" do
    perform_enqueued_jobs { ask_from_app(@user.email_address) }

    travel SignInLink::EMAIL_LIFETIME + 1.minute
    get emailed_link
    assert_redirected_to new_session_path
  end

  test "a link to an address someone moved away from no longer opens their account" do
    perform_enqueued_jobs { ask_from_app(@user.email_address) }
    @user.update!(email_address: "moved@example.com")

    post sign_in_path, params: { token: emailed_token, name: "Someone else" }
    assert_empty @user.sessions
  end

  test "refuses something that is not an address" do
    [ "", "nope", "a@example.com\nbcc: b@example.com" ].each do |address|
      assert_no_enqueued_emails { ask_for_link(address) }
      assert_response :unprocessable_entity
    end
    post sign_in_request_path, params: { email_address: { a: "b" } }
    assert_response :unprocessable_entity
  end

  test "asking on the web emails only a code, which signs in where it was asked for" do
    perform_enqueued_jobs { ask_for_link(@user.email_address) }
    email = ActionMailer::Base.deliveries.last
    assert_equal "Your Joffre sign-in code", email.subject
    [ email.text_part, email.html_part ].each { |part| assert_no_match(/token=/, part.decoded) }
    follow_redirect!
    assert_select ".note", /Type the code from it here/
    assert_select ".link-list a[href='#{password_session_path}']", "Sign in with a password"

    patch sign_in_request_path, params: { code: " #{emailed_code.insert(3, " ")} " }
    assert_match %r{/sign-in\?token=}, response.location
    follow_redirect!
    assert_select "form[data-passkey-support-submit-value=true]"
    post sign_in_path, params: { token: css_select("input[name=token]").first["value"] }
    assert_equal 1, @user.sessions.count
  end

  test "asking in the app emails only a link" do
    perform_enqueued_jobs { ask_from_app(@user.email_address) }
    email = ActionMailer::Base.deliveries.last
    assert_equal "Your Joffre sign-in link", email.subject
    assert_match "token=", email.html_part.decoded
    [ email.text_part, email.html_part ].each { |part| assert_not_includes part.decoded, emailed_code }
    follow_redirect!
    assert_select ".note", /Tap the button in it/
    assert_select ".note", /If the button opens somewhere else/
  end

  test "asking in an iPhone app that opens links emails a link and a code" do
    perform_enqueued_jobs { ask_for_link(@user.email_address, email_kind: "both") }
    email = ActionMailer::Base.deliveries.last
    assert_equal "#{emailed_code} is your Joffre sign-in code", email.subject
    [ email.text_part, email.html_part ].each do |part|
      assert_match "token=", part.decoded
      assert_includes part.decoded, SignInLink.code_for(emailed_token)
    end
    follow_redirect!
    assert_select ".note", /Tap the button in it, or type its code here/
    assert_select ".note", text: /opens somewhere else/, count: 0

    get emailed_link
    assert_select "form[data-passkey-support-submit-value=true]"
    patch sign_in_request_path, params: { code: emailed_code }
    follow_redirect!
    post sign_in_path, params: { token: css_select("input[name=token]").first["value"] }
    assert_equal 1, @user.sessions.count
  end

  test "Outlook and Hotmail addresses get their own junk mail steps" do
    { "someone@hotmail.ca" => true, "someone@live.com" => true, "someone@gmail.com" => false, "hotmail.com@example.com" => false }.each do |address, microsoft|
      ask_for_link(address)
      follow_redirect!
      assert_select ".note.-junk", text: /safe senders/, count: microsoft ? 1 : 0
      assert_select ".note.-junk", text: /Look in your junk mail.*not junk/m
    end
  end

  test "an unknown kind of email is a code" do
    perform_enqueued_jobs { ask_for_link(@user.email_address, email_kind: "nonsense") }
    assert_equal "Your Joffre sign-in code", ActionMailer::Base.deliveries.last.subject
  end

  test "a link opened where it was asked for signs in by itself" do
    perform_enqueued_jobs { ask_from_app(@user.email_address) }
    get emailed_link
    assert_select "form[data-passkey-support-submit-value=true]"
    assert_select ".big-code", 0
  end

  test "a link opened elsewhere offers to sign in there, or shows the code to type where it was asked for" do
    perform_enqueued_jobs { ask_from_app(@user.email_address) }
    link, code = emailed_link, emailed_code

    open_session do |elsewhere|
      elsewhere.get link
      assert_equal "Sign in here", elsewhere.css_select("input[type=submit]").first["value"]
      assert_equal code, elsewhere.css_select(".big-code").text
      assert_empty elsewhere.css_select("form[data-passkey-support-submit-value=true]")
    end

    patch sign_in_request_path, params: { code: }
    follow_redirect!
    assert_select ".big-code", 0
    post sign_in_path, params: { token: css_select("input[name=token]").first["value"] }
    assert_equal 1, @user.sessions.count
  end

  test "a new address opened where it was asked for still waits for a name" do
    perform_enqueued_jobs { ask_from_app("new@example.com") }
    get emailed_link
    assert_select "form[data-passkey-support-submit-value=true]", 0
  end

  test "a code that can no longer be typed isn't shown" do
    perform_enqueued_jobs { ask_from_app(@user.email_address) }
    SignInLink.last.update!(code_attempts: SignInLink::CODE_ATTEMPTS)
    reset!
    get emailed_link
    assert_select ".big-code", 0

    get sign_in_path(token: SignInLink.issue(@user))
    assert_response :success
    assert_select ".big-code", 0
  end

  test "opening the real browser keeps the page someone came for" do
    get join_game_path("ABC123")
    follow_redirect!
    assert_select "a[hidden][data-controller=real-browser][href^='intent://www.example.com/join/ABC123#Intent;scheme=http;']"
  end

  test "a used code says so" do
    perform_enqueued_jobs { ask_for_link(@user.email_address) }
    patch sign_in_request_path, params: { code: emailed_code }

    patch sign_in_request_path, params: { code: emailed_code }
    assert_redirected_to new_session_path
    assert_equal "That code was already used or has expired. Ask for a new email.", flash[:alert]
  end

  test "a code says so once its link was used, even when signed in" do
    perform_enqueued_jobs { ask_from_app(@user.email_address) }
    post sign_in_path, params: { token: emailed_token }

    patch sign_in_request_path, params: { code: emailed_code }
    assert_redirected_to root_path
    follow_redirect!
    assert_select ".flash-alert", /already used or has expired/
  end

  test "an expired code says so, on the page and when typed" do
    2.times do |typed|
      perform_enqueued_jobs { ask_for_link(@user.email_address) }
      travel SignInLink::EMAIL_LIFETIME + 1.minute
      typed.zero? ? get(sign_in_request_path) : patch(sign_in_request_path, params: { code: emailed_code })
      assert_redirected_to new_session_path
      follow_redirect!
      assert_select ".flash-alert", /already used or has expired/
    end
  end

  test "the code page without a request goes to sign in quietly" do
    get sign_in_request_path
    assert_redirected_to new_session_path
    assert_nil flash[:alert]
  end

  test "a used or expired link says so" do
    perform_enqueued_jobs { ask_from_app(@user.email_address) }
    post sign_in_path, params: { token: emailed_token }
    get emailed_link
    follow_redirect!
    assert_select ".flash-alert", /already used or has expired/

    delete session_path
    get emailed_link
    follow_redirect!
    assert_select ".flash-alert", /already used or has expired/
  end

  test "a code can only be guessed a few times" do
    perform_enqueued_jobs { ask_from_app(@user.email_address) }
    wrong = emailed_code == "000000" ? "111111" : "000000"

    SignInLink::CODE_ATTEMPTS.times do
      patch sign_in_request_path, params: { code: wrong }
      assert_redirected_to sign_in_request_path
    end
    patch sign_in_request_path, params: { code: emailed_code }
    assert_redirected_to sign_in_request_path
    get emailed_link
    assert_response :success
  end

  test "a code only works where the email was asked for" do
    perform_enqueued_jobs { ask_for_link(@user.email_address) }
    reset!

    patch sign_in_request_path, params: { code: emailed_code }
    assert_redirected_to new_session_path
  end

  test "the bot check comes before the limit on each address" do
    callbacks = SignInRequestsController._process_action_callbacks.map(&:filter)
    limits = callbacks.each_index.select { |index| callbacks[index].is_a?(Proc) }

    assert_operator callbacks.index(:require_human), :<, limits.last
  end

  test "the bot check guards the emails" do
    with_turnstile do |tokens|
      get new_session_path, headers: { "Accept-Language" => "fr-CA" }
      assert_select "[data-controller=turnstile][data-turnstile-language-value=fr][data-turnstile-site-key-value=test-site-key]"

      assert_no_enqueued_emails { ask_for_link("new@example.com") }
      assert_response :unprocessable_entity
      assert_select ".flash-alert", /not a robot/

      assert_enqueued_emails(1) { ask_for_link("new@example.com", "cf-turnstile-response" => "token") }
      assert_equal [ "token" ], tokens
    end
  end

  test "the link goes back to the page that asked for a sign in, even in another browser" do
    get join_game_path("ABC123")
    perform_enqueued_jobs { ask_from_app("new@example.com") }

    reset!
    post sign_in_path, params: { token: emailed_token, name: "Newcomer", offer_passkey: "1" }
    assert_redirected_to new_passkey_path(offer: 1)
    follow_redirect!
    assert_select "a.button[href='#{join_game_path("ABC123")}']"
  end

  test "the email follows the account's language, or the visitor's" do
    @user.update!(locale: "fr")
    perform_enqueued_jobs { ask_from_app(@user.email_address) }
    assert_equal "Votre lien de connexion à Joffre", ActionMailer::Base.deliveries.last.subject

    patch locale_path, params: { locale: "fr" }
    perform_enqueued_jobs { ask_from_app("new@example.com") }
    assert_match "Touchez le bouton", ActionMailer::Base.deliveries.last.text_part.decoded

    post sign_in_path, params: { token: emailed_token, name: "Nouveau" }
    assert_equal "fr", User.find_by!(email_address: "new@example.com").locale
  end

  test "the old sign up address leads to sign in" do
    get "/registration/new"
    assert_redirected_to "/session/new"
  end

  private

  def ask_for_link(email_address, params = {})
    post sign_in_request_path, params: { email_address:, **params }
  end

  def ask_from_app(email_address)
    ask_for_link(email_address, email_kind: "link")
  end

  def emailed_code
    ActionMailer::Base.deliveries.last.text_part.decoded[/\b\d{6}\b/] || SignInLink.code_for(emailed_token)
  end

  def emailed_link
    ActionMailer::Base.deliveries.last.text_part.decoded[%r{https?://\S+/sign-in\?token=\w+}].then { |link| URI(link).request_uri }
  end

  def emailed_token
    emailed_link.split("token=").last
  end
end
