require "application_system_test_case"

class NewGameTest < ApplicationSystemTestCase
  setup do
    users(:one).update!(password: "password")
    visit password_session_path
    fill_in "email_address", with: users(:one).email_address
    fill_in "password", with: "password"
    click_on "Sign in"
    assert_no_field "password"
    visit new_game_path
  end

  test "a game starts without opening the rules" do
    assert_no_field "Target score"
    fill_in "Name", with: "Friday night"
    click_on "Create Game"

    assert_selector "h1", text: "Friday night"
  end

  test "a game starts with the name already filled in" do
    name = find_field("Name").value
    assert_includes I18n.t("games.names"), name
    click_on "Create Game"

    assert_selector "h1", text: name
  end

  test "typing replaces the name already filled in" do
    find_field("Name").click
    find_field("Name").native.send_keys("Friday night")
    click_on "Create Game"

    assert_selector "h1", text: /\AFriday night\z/
  end

  test "a missing rule opens the fold again" do
    fill_in "Name", with: "Friday night"
    find("summary", text: "Customize the rules").click
    fill_in "Target score", with: ""
    find("summary", text: "Customize the rules").click
    assert_no_field "Target score"
    click_on "Create Game"

    assert_field "Target score", focused: true
    assert_no_text "The standard rules are already set"
  end
end
