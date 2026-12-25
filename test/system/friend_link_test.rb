require "application_system_test_case"

class FriendLinkTest < ApplicationSystemTestCase
  setup do
    @user = users(:one)
    @user.update!(password: "password")
    visit password_session_path
    fill_in "email_address", with: @user.email_address
    fill_in "password", with: "password"
    click_on "Sign in"
    assert_text "Welcome to Joffre"
  end

  test "the shared message ends with the link itself" do
    visit friendships_path
    execute_script "navigator.canShare = () => true; navigator.share = async (data) => { window.shared = data }"
    find("#friend-link button").click

    shared = evaluate_script("window.shared")
    assert_nil shared["url"]
    assert shared["text"].end_with?("\n#{find("#friend-link .link").value}")
  end

  test "a new link replaces the old one on the page" do
    visit friendships_path
    old_link = find("#friend-link .link").value
    accept_confirm { click_on "Make a new link" }

    assert_text "Your new link is ready."
    assert_not_equal old_link, find("#friend-link .link").value
  end
end
