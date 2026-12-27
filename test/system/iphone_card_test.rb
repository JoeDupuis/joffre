require "application_system_test_case"

class IphoneCardTest < ApplicationSystemTestCase
  CHROME = "Mozilla/5.0 (iPhone; CPU iPhone OS 26_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) CriOS/158.0.7204.119 Mobile/15E148 Safari/604.1"
  MAC = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.5 Safari/605.1.15"

  setup do
    Feature.named("early_notice").switch(true)
    users(:one).update!(password: "password")
    visit password_session_path
    fill_in "email_address", with: users(:one).email_address
    fill_in "password", with: "password"
    click_on "Sign in", exact: true
    assert_selector "body[data-player='#{users(:one).id}']"
    browse_as CHROME
  end

  teardown { browse_as "" }

  test "the card stays until it is closed, then the next message shows" do
    2.times do
      visit root_path
      assert_text "Joffre has an app"
      assert_no_text "Joffre is still new"
    end

    click_on "No thanks"
    assert_no_text "Joffre has an app"
    assert_text "Joffre is still new"

    visit root_path
    assert_text "Joffre is still new"
    assert_no_selector "#iphone_card", visible: :all
  end

  test "an iPad that looks like a Mac gets the card, a Mac doesn't" do
    browse_as MAC
    visit root_path
    assert_text "Joffre is still new"
    assert_no_text "Joffre has an app"

    page.driver.browser.execute_cdp("Emulation.setTouchEmulationEnabled", enabled: true, maxTouchPoints: 5)
    visit root_path
    assert_text "Joffre has an app"
    assert_no_text "Joffre is still new"
    execute_script "window.morphed = false; addEventListener('turbo:morph', () => window.morphed = true); Turbo.session.refresh(location.href)"
    assert_selector("body") { evaluate_script("window.morphed") }
    assert_text "Joffre has an app"
  ensure
    page.driver.browser.execute_cdp("Emulation.setTouchEmulationEnabled", enabled: false)
  end

  test "the iPhone app never shows it" do
    script = page.driver.browser.execute_cdp("Page.addScriptToEvaluateOnNewDocument", source: "window.webkit = { messageHandlers: { joffreApp: { postMessage() {} } } }")
    visit root_path
    assert_selector ".home-nav"
    assert_selector "#iphone_card", visible: :hidden
    assert_no_text "Joffre has an app"
    page.driver.browser.execute_cdp("Page.removeScriptToEvaluateOnNewDocument", identifier: script["identifier"])
  end

  private

  def browse_as(agent)
    page.driver.browser.execute_cdp("Network.setUserAgentOverride", userAgent: agent)
  end
end
