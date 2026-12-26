require "application_system_test_case"

class AndroidInvitationTest < ApplicationSystemTestCase
  CHROME = "Mozilla/5.0 (Linux; Android 16; Pixel 9) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/158.0.0.0 Mobile Safari/537.36"
  WEB_VIEW = "Mozilla/5.0 (Linux; Android 16; Pixel 9; wv) AppleWebKit/537.36 (KHTML, like Gecko) Version/4.0 Chrome/158.0.0.0 Mobile Safari/537.36"

  setup do
    Feature.named("android_test").switch(true)
    users(:one).update!(password: "password")
    visit password_session_path
    fill_in "email_address", with: users(:one).email_address
    fill_in "password", with: "password"
    click_on "Sign in", exact: true
    assert_selector "body[data-player='#{users(:one).id}']"
  end

  teardown { browse_as "" }

  test "the invitation shows once, stays while the page refreshes and leads to the list" do
    browse_as CHROME
    visit root_path
    assert_text "Try the Android app"

    execute_script "window.morphed = false; addEventListener('turbo:morph', () => window.morphed = true); Turbo.session.refresh(location.href)"
    assert_selector("body") { evaluate_script("window.morphed") }
    assert_text "Try the Android app"

    click_on "I’d like to try it"
    fill_in "Your Google account email", with: "me@gmail.com"
    click_on "Sign me up"
    assert_text "You’re on the list!"
    assert_no_text "Try the Android app"

    AndroidTester.sole.add!("me@gmail.com")
    execute_script "window.morphed = false; Turbo.session.refresh(location.href)"
    assert_link "Get the app"
    execute_script "window.morphed = false; Turbo.session.refresh(location.href)"
    assert_selector("body") { evaluate_script("window.morphed") }
    assert_link "Get the app"
  end

  test "an ignored invitation doesn't come back" do
    browse_as CHROME
    visit root_path
    assert_text "Try the Android app"
    visit root_path
    assert_selector ".home-nav"
    assert_no_selector ".android-card", visible: :all
  end

  test "the message that Joffre is new never sits beside the invitation" do
    Feature.named("early_notice").switch(true)
    browse_as CHROME
    visit root_path
    assert_text "Try the Android app"

    execute_script "window.morphed = false; addEventListener('turbo:morph', () => window.morphed = true); Turbo.session.refresh(location.href)"
    assert_selector("body") { evaluate_script("window.morphed") }
    assert_text "Try the Android app"
    assert_no_text "Joffre is still new"

    click_on "No thanks"
    assert_text "Joffre is still new"
  end

  test "an open invitation leaves once the app was opened elsewhere" do
    browse_as CHROME
    visit root_path
    assert_text "Try the Android app"
    users(:one).update!(android_app_opened_at: Time.current)
    execute_script "Turbo.session.refresh(location.href)"
    assert_no_selector ".android-card", visible: :all
  end

  test "the way to the app survives the back button" do
    AndroidTester.create!(user: users(:one), email_address: "me@gmail.com", added_at: Time.current)
    browse_as CHROME
    visit root_path
    assert_link "Get the app"
    click_on "My Games", match: :first
    assert_current_path games_path
    page.go_back
    assert_current_path root_path
    assert_link "Get the app"
  end

  test "no thanks hides it" do
    browse_as CHROME
    visit root_path
    click_on "No thanks"
    assert_no_selector ".android-card", visible: :all
  end

  test "the app never shows it and remembers the player" do
    browse_as WEB_VIEW
    script = page.driver.browser.execute_cdp("Page.addScriptToEvaluateOnNewDocument", source: "window.joffreApp = { postMessage() {} }")
    visit root_path
    assert_selector ".home-nav"
    assert_no_text "Try the Android app"
    Timeout.timeout(5) { sleep 0.05 until users(:one).reload.android_app_opened_at }
    page.driver.browser.execute_cdp("Page.removeScriptToEvaluateOnNewDocument", identifier: script["identifier"])

    browse_as CHROME
    visit root_path
    assert_selector ".home-nav"
    assert_no_selector ".android-card", visible: :all
  end

  private

  def browse_as(agent)
    page.driver.browser.execute_cdp("Network.setUserAgentOverride", userAgent: agent)
  end
end
