require "test_helper"

class GamesHelperTest < ActionView::TestCase
  test "signed_points formats trick and round values" do
    assert_equal "+1", signed_points(1)
    assert_equal "+6", signed_points(6)
    assert_equal "−2", signed_points(-2)
    assert_equal "0", signed_points(0)
  end

  test "game status and the scoreboard both use the viewer's partnership" do
    game = games(:playing_game)
    game.update_column(:status, Game.statuses[:done])
    game.round_scores.create!(number: 1, team: 1, score: 48)
    game.round_scores.create!(number: 1, team: 2, score: -18)

    assert_equal "You won", game_status_text(game, players(:playing_game_player_one))
    assert_equal "Opponents won", game_status_text(game, players(:playing_game_player_two))
    assert_equal "−18", score_text(team_scores(game)[2])
  end

  test "a game in progress shows its phase separately from the scores" do
    game = games(:playing_game)
    game.round_scores.create!(number: 1, team: 1, score: -7)
    game.round_scores.create!(number: 1, team: 2, score: 9)

    assert_equal "Playing", game_status_text(game, players(:playing_game_player_one))
    assert_equal [ "−7", "9" ], team_scores(game).values.map { |score| score_text(score) }

    I18n.with_locale(:fr) do
      assert_equal "En jeu", game_status_text(game, players(:playing_game_player_one))
      assert_equal [ "−7", "9" ], team_scores(game).values.map { |score| score_text(score) }
    end
  end

  test "a full lobby with uneven teams is not shown as ready" do
    game = games(:full_game)
    game.players.team_two.first.update!(team: 1)
    assert_equal "Uneven teams", game_status_text(game, players(:full_game_player_one))
  end

  test "team_side_class marks the current player's team as us" do
    assert_equal "-us", team_side_class(2, players(:playing_game_player_two))
    assert_equal "-them", team_side_class(1, players(:playing_game_player_two))
    assert_nil team_side_class(1, nil)
  end
end
