require "application_system_test_case"

class TurnClockTest < ApplicationSystemTestCase
  setup do
    @game = games(:playing_game)
    @game.update!(turn_limit: :quick)
    @you = players(:playing_game_player_one)
    @you.user.update!(password: "password")
    @game.bids.create!(player: @you, amount: 6) if @game.bids.none?
  end

  test "the countdown only shows near the end of a turn" do
    open_table
    assert_text "Your turn — play a card"
    assert_no_selector ".turn-clock"

    @game.update_columns(turn_ends_at: 40.seconds.from_now)
    @game.broadcast_refresh

    assert_selector ".turn-clock", text: /\A[34]\d s\z/
    assert_selector ".table-app.-running-out"
  end

  test "a bot plays when time runs out, and I can take my seat back" do
    open_table
    @you.update!(missed_turns: 1)

    @game.update_columns(turn_ends_at: 1.second.ago)
    BotTurnJob.perform_now(Game.find(@game.id))

    assert_text "A bot is playing for you"
    assert_equal 7, @you.cards.in_hand.count
    assert_selector ".hand .slot", count: 7
    assert_no_selector ".hand .slot.-playable"

    click_on "I'm back"
    assert_no_text "A bot is playing for you"
    assert_not @you.reload.away?
  end

  test "one missed turn is explained to the player" do
    open_table
    @game.update_columns(turn_ends_at: 1.second.ago)
    BotTurnJob.perform_now(Game.find(@game.id))

    assert_text "A bot played for you"
  end

  private

  def open_table
    visit password_session_path
    fill_in "email_address", with: @you.user.email_address
    fill_in "password", with: "password"
    click_on "Sign in"
    assert_no_current_path password_session_path
    visit game_path(@game)
    assert_selector ".hand .slot"
  end
end
