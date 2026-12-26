require "application_system_test_case"

class BotsTest < ApplicationSystemTestCase
  setup do
    @user = User.create!(name: "Alice", email_address: "alice@joffre.test", password: "password")
  end

  test "one person plays a whole hand with three bots" do
    visit password_session_path
    fill_in "email_address", with: @user.email_address
    fill_in "password", with: "password"
    click_on "Sign in"
    click_on "New Game"
    fill_in "Name", with: "Solo"
    click_on "Create Game"
    click_on "Fill empty seats"
    assert_text "Bots added."
    click_on "Start Game"
    assert_selector ".flash-alert", text: "Game started."
    assert_selector ".seat .name", text: "Bot", count: 3

    game = Game.find_by!(name: "Solo")
    seat = game.players.find_by!(user: @user)
    assert_no_selector ".flash-alert", wait: 8
    assert_text "Your turn — make a bid"
    find("button[aria-label='How to bid']").click
    assert_selector "dialog#bid-guide", text: "The first card sets trump"
    find("#bid-guide button[aria-label='Close']").click
    assert_no_selector "dialog#bid-guide"
    game.highest_bid ? click_on("Pass") : click_on(game.minimum_bid.to_s)

    8.times do |played|
      assert_selector ".hand .slot", count: 8 - played
      assert_text "Your turn — play a card"
      find(".hand .slot.-playable", match: :first).click
    end

    within("#round-result") { assert_text(/hand 1/i) }
    assert_equal 8, seat.reload.cards.in_hand.count
  end
end
