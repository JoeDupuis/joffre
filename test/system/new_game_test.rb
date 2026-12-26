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
    assert_field "Name", with: "User One’s table"
    click_on "Create Game"

    assert_selector "h1", text: "User One’s table"
  end

  test "the folded rules show exactly what the host chose" do
    assert_selector ".stat", text: /Starting bid\s+6/
    assert_selector ".stat", text: /Target score\s+41/
    assert_no_text "Hide the previous trick"

    find("summary", text: "Customize the rules").click
    select "7", from: "Starting bid"
    fill_in "Target score", with: "40"
    select "5 minutes", from: "Time per turn"
    choose "The next player deals a new hand."
    check "Hide the previous trick"
    find("summary", text: "Customize the rules").click

    within ".rule-summary" do
      assert_selector ".stat", text: /Starting bid\s+7/
      assert_selector ".stat", text: /Target score\s+40/
      assert_selector ".stat", text: /Time per turn\s+5 minutes/
      assert_text "If everyone passes, the deal moves"
      assert_text "Hide the previous trick"
      assert_no_text "If everyone passes, the dealer must bid"
    end

    fill_in "Name", with: "Changed my mind"
    click_on "Create Game"
    assert_selector "h1", text: "Changed my mind"
    assert_text "Hide the previous trick"
  end

  test "the join field shows the code from a pasted invitation" do
    visit new_games_player_path
    fill_in "Game Code", with: URI.join(current_url, "/join/abc123").to_s
    assert_field "Game Code", with: "ABC123"
    fill_in "Game Code", with: "dfg - 456"
    assert_field "Game Code", with: "DFG456"
  end

  test "a missing rule opens the fold again" do
    fill_in "Name", with: "Friday night"
    find("summary", text: "Customize the rules").click
    fill_in "Target score", with: ""
    find("summary", text: "Customize the rules").click
    assert_no_field "Target score"
    click_on "Create Game"

    assert_field "Target score", focused: true
    assert_no_selector ".rule-summary"
  end
end
