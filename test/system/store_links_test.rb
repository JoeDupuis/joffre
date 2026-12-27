require "application_system_test_case"

class StoreLinksTest < ApplicationSystemTestCase
  MAC = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.5 Safari/605.1.15"

  teardown do
    page.driver.browser.execute_cdp("Network.setUserAgentOverride", userAgent: "")
    page.driver.browser.execute_cdp("Emulation.setTouchEmulationEnabled", enabled: false)
  end

  test "an iPad shows one badge, in the card" do
    page.driver.browser.execute_cdp("Network.setUserAgentOverride", userAgent: MAC)
    visit new_session_path
    assert_selector ".store-links .store-badge"
    assert_no_selector "#iphone_card"

    page.driver.browser.execute_cdp("Emulation.setTouchEmulationEnabled", enabled: true, maxTouchPoints: 5)
    visit new_session_path
    assert_selector "#iphone_card .store-badge"
    assert_no_selector ".store-links"
  end

  test "neither app shows the badge" do
    [ "window.joffreApp = { postMessage() {}, addEventListener() {} }", "window.webkit = { messageHandlers: { joffreApp: { postMessage() {} } } }" ].each do |source|
      script = page.driver.browser.execute_cdp("Page.addScriptToEvaluateOnNewDocument", source:)
      visit new_session_path
      assert_selector "h1", text: "Sign in"
      assert_selector ".store-links", visible: :hidden
      page.driver.browser.execute_cdp("Page.removeScriptToEvaluateOnNewDocument", identifier: script["identifier"])
    end
  end
end
