require "application_system_test_case"

class FriendCodeTest < ApplicationSystemTestCase
  setup do
    @user = users(:one)
    @user.update!(password: "password")
  end

  test "tapping your friend code copies it" do
    sign_in
    page.driver.browser.execute_cdp("Browser.grantPermissions", origin: page.server.base_url, permissions: %w[ clipboardReadWrite clipboardSanitizedWrite ])

    find(".friend-code .code", text: @user.user_code).click

    assert_selector ".friend-code .status", text: "Copied!"
    assert_equal @user.user_code, page.evaluate_async_script("navigator.clipboard.readText().then(arguments[0])")
    assert_selector ".friend-code .status", text: /\ACopy\z/
  end

  test "your friend code gets selected when the browser cannot copy" do
    sign_in
    page.execute_script("navigator.clipboard.writeText = () => Promise.reject(new DOMException('no', 'NotAllowedError'))")

    find(".friend-code .copy").click

    assert_equal @user.user_code, page.evaluate_async_script("setTimeout(() => arguments[0](getSelection().toString().trim()), 200)")
    assert_selector ".friend-code .status", text: /\ACopy\z/
  end

  test "coming back to the page after copying offers to copy again" do
    sign_in
    page.execute_script("navigator.clipboard.writeText = () => Promise.resolve()")

    find(".friend-code .copy").click
    assert_selector ".friend-code .status", text: "Copied!"
    click_on "My Games"
    assert_current_path games_path
    page.go_back

    assert_selector ".friend-code .status", text: /\ACopy\z/
  end

  private

  def sign_in
    visit password_session_path
    fill_in "email_address", with: @user.email_address
    fill_in "password", with: "password"
    click_on "Sign in"
    assert_text "Welcome to Joffre"
  end
end
