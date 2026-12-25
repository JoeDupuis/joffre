require "application_system_test_case"

class OpenInAppTest < ApplicationSystemTestCase
  IPHONE_MESSENGER = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_6 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/22G86 [FBAN/MessengerLiteForiOS;FBAV/520.0.0;FBBV/1;FBDV/iPhone15,2;FBMD/iPhone;FBSN/iOS;FBSV/18.6]"
  ANDROID_MESSENGER = "Mozilla/5.0 (Linux; Android 16; Pixel 7 Pro; wv) AppleWebKit/537.36 (KHTML, like Gecko) Version/4.0 Chrome/140.0.0.0 Mobile Safari/537.36 [FB_IAB/Orca-Android;FBAV/520.0.0;]"

  setup do
    Rails.configuration.x.apple_push.team_id = "TEAM123456"
    Rails.configuration.x.old_host = "joffre.dupuis.io"
    @game = games(:one)
    users(:one).update!(password: "password")
  end

  teardown do
    Rails.configuration.x.apple_push.team_id = nil
    Rails.configuration.x.old_host = nil
    page.driver.browser.execute_cdp("Network.setUserAgentOverride", userAgent: "")
  end

  test "a game opened inside Messenger offers the app" do
    sign_in

    browse_as IPHONE_MESSENGER
    assert_link "Open in the Joffre app"
    assert_text "Nothing happens?"
    assert_no_link "Open in Joffre or your browser"

    browse_as ANDROID_MESSENGER
    assert_link "Open in Joffre or your browser"
    assert_no_text "Nothing happens?"
    assert_no_link "Open in the Joffre app"
  end

  test "the button stays when the waiting room refreshes" do
    sign_in
    browse_as ANDROID_MESSENGER
    assert_link "Open in Joffre or your browser"

    execute_script "window.morphed = false; addEventListener('turbo:morph', () => window.morphed = true); Turbo.session.refresh(location.href)"
    assert_selector "body" do
      evaluate_script("window.morphed")
    end
    assert_selector "a[data-real-browser-phone-value=android]:not([hidden])"
    assert_link "Open in Joffre or your browser"
  end

  test "an ordinary browser gets no button" do
    sign_in
    visit join_game_path(@game.game_code)
    assert_selector "h1", text: @game.name
    assert_no_link "Open in the Joffre app"
    assert_no_link "Open in Joffre or your browser"
  end

  private

  def sign_in
    visit password_session_path
    fill_in "email_address", with: users(:one).email_address
    fill_in "password", with: "password"
    click_on "Sign in", exact: true
    assert_selector "body[data-player='#{users(:one).id}']"
  end

  def browse_as(agent)
    page.driver.browser.execute_cdp("Network.setUserAgentOverride", userAgent: agent)
    visit join_game_path(@game.game_code)
    assert_selector "h1", text: @game.name
  end
end
