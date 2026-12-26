require "test_helper"

class QuickGamesControllerTest < ActionDispatch::IntegrationTest
  test "a quick game deals a full untimed hand with three bots and preserves the next custom game's settings" do
    player = users(:one)
    sign_in_as player
    post games_url, params: { game: { name: "Our game", minimum_bid: 7, max_score: 50, hide_last_trick: true } }

    assert_difference("Game.count") do
      post quick_game_url, params: { game: { name: "Ignored", max_score: 3, hide_last_trick: true } }
    end

    game = Game.last
    assert_redirected_to game_path(game)
    assert game.quick_play?
    assert game.bidding?
    assert_equal player, game.owner
    assert_equal player, game.dealer.user
    assert game.teams_balanced?
    assert_equal 3, game.users.bots.count
    assert_equal [ 8, 8, 8, 8 ], game.players.map { |seat| seat.cards.count }
    assert_equal Game.new.slice(*Game::RULES), game.slice(*Game::RULES)
    assert_equal 50, Game.with_usual_rules(player).max_score
    assert Game.with_usual_rules(player).hide_last_trick?
    follow_redirect!
    assert_select ".table-app"
    assert_select ".seat svg.photo use[href*='faces']", 3
    assert_select ".seat .name .bot", 3
    assert_select ".seat.-partner .role", text: "Partner"
  end

  test "requires a session outside the local development game" do
    assert_no_difference("Game.count") do
      post quick_game_url, params: { local: "1" }
    end
    assert_redirected_to new_session_path
  end

  test "the guide is available without signing in" do
    get guide_url
    assert_response :success
    assert_select "h1", I18n.t("pages.guide.title")
    assert_select ".rules"
  end
end
