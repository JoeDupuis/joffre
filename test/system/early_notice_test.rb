require "application_system_test_case"

class EarlyNoticeTest < ApplicationSystemTestCase
  setup do
    Feature.named("early_notice").switch(true)
    users(:one).update!(password: "password")
  end

  test "browsers show the notice" do
    sign_in
    visit root_path
    assert_selector ".early-notice"
  end

  test "the iPhone app never shows the notice" do
    in_iphone_app do
      sign_in
      visit root_path
      assert_selector ".home-nav"
      assert_selector ".early-notice", visible: :hidden

      click_link "My Games", match: :first
      assert_current_path games_path
      assert_selector ".early-notice", visible: :hidden
    end
  end

  private

  def sign_in
    visit password_session_path
    fill_in "email_address", with: users(:one).email_address
    fill_in "password", with: "password"
    click_on "Sign in", exact: true
    assert_selector "body[data-player='#{users(:one).id}']"
  end

  def in_iphone_app
    browser = page.driver.browser
    script = browser.execute_cdp("Page.addScriptToEvaluateOnNewDocument", source: "window.webkit = { messageHandlers: { joffreApp: { postMessage() {} } } }")
    yield
  ensure
    browser.execute_cdp("Page.removeScriptToEvaluateOnNewDocument", identifier: script["identifier"]) if script
  end
end
