require "test_helper"

class Games::ReturnsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @game = games(:bidding_game)
    @game.update!(turn_limit: :quick)
    @game.deal_cards!
    @game.start_turn!
  end

  test "an away player takes the seat back" do
    player = players(:bidding_game_player_two)
    player.update!(missed_turns: 2)
    sign_in_as(player.user)

    get game_url(@game)
    assert_select ".back-button", "I'm back"

    post game_return_url(@game)
    assert_redirected_to @game
    assert_not player.reload.away?
  end

  test "someone who is not in the game is turned away" do
    sign_in_as(users(:one))
    post game_return_url(games(:two))

    assert_redirected_to games_path
  end

  test "the new game form keeps the last time per turn" do
    sign_in_as(users(:one))
    post games_url, params: { game: { name: "Quick one", turn_limit: "quick", minimum_bid: 6, max_score: 41, all_players_pass_strategy: "dealer_must_bid" } }
    assert_predicate Game.last, :quick?

    get new_game_url
    assert_select "select[name='game[turn_limit]'] option[selected]", "5 minutes"
  end
end
