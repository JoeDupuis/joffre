require "application_system_test_case"

class OpenedInTest < ApplicationSystemTestCase
  SAFARI = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_1 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.1 Mobile/15E148 Safari/604.1"
  MAC = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.5 Safari/605.1.15"
  IPHONE_APP = "window.webkit = { messageHandlers: { joffreApp: { postMessage() {} } } }"

  teardown do
    page.driver.browser.execute_cdp("Network.setUserAgentOverride", userAgent: "")
    page.driver.browser.execute_cdp("Emulation.setTouchEmulationEnabled", enabled: false)
    page.driver.browser.execute_cdp("Page.removeScriptToEvaluateOnNewDocument", identifier: @script["identifier"]) if @script
  end

  test "a sign-in from an iPhone browser says so" do
    browse_as(SAFARI)
    assert_equal [ "iPhone browser" ], devices_after_sign_in
  end

  test "a sign-in from the iPhone app says so" do
    browse_as(SAFARI)
    inside_the_app
    assert_equal [ "iPhone app" ], devices_after_sign_in
  end

  test "an iPad is not taken for a Mac" do
    browse_as(MAC)
    page.driver.browser.execute_cdp("Emulation.setTouchEmulationEnabled", enabled: true, maxTouchPoints: 5)
    inside_the_app
    assert_equal [ "iPad app" ], devices_after_sign_in
  end

  private

  def devices_after_sign_in
    visit password_session_path
    fill_in "email_address", with: users(:one).email_address
    fill_in "password", with: "password"
    click_on "Sign in", exact: true
    assert_selector "body[data-player='#{users(:one).id}']"
    users(:one).reload.devices
  end

  def inside_the_app
    @script = page.driver.browser.execute_cdp("Page.addScriptToEvaluateOnNewDocument", source: IPHONE_APP)
  end

  def browse_as(agent)
    page.driver.browser.execute_cdp("Network.setUserAgentOverride", userAgent: agent)
  end
end
