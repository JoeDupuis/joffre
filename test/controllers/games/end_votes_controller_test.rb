require "test_helper"

module Games
  class EndVotesControllerTest < ActionDispatch::IntegrationTest
    setup do
      @game = games(:playing_game)
    end

    test "a player can vote to end the game" do
      sign_in_as(users(:two))

      post game_end_vote_url(@game)

      assert_redirected_to @game
      assert players(:playing_game_player_two).reload.voted_to_end?
      assert @game.reload.playing?
    end

    test "the third vote ends the game" do
      players(:playing_game_player_one).update!(voted_to_end: true)
      players(:playing_game_player_two).update!(voted_to_end: true)
      sign_in_as(users(:no_friends))

      post game_end_vote_url(@game)

      assert_redirected_to @game
      assert @game.reload.ended?
    end

    test "a player can take back their vote" do
      players(:playing_game_player_two).update!(voted_to_end: true)
      sign_in_as(users(:two))

      delete game_end_vote_url(@game)

      assert_redirected_to @game
      assert_not players(:playing_game_player_two).reload.voted_to_end?
    end

    test "someone outside the game cannot vote" do
      sign_in_as(users(:stranger_two))

      post game_end_vote_url(@game)

      assert_redirected_to games_path
      assert_equal 0, @game.end_votes
    end

    test "cannot vote in a game that has not started" do
      sign_in_as(users(:one))

      post game_end_vote_url(games(:one))

      assert_redirected_to games(:one)
      assert_not_nil flash[:alert]
      assert_not players(:one).reload.voted_to_end?
    end

    test "the table menu shows the vote button" do
      sign_in_as(users(:two))

      get game_url(@game)

      assert_select "form[action='#{game_end_vote_path(@game)}']"
    end

    test "an ended game shows the ended screen" do
      @game.update!(status: :ended)
      sign_in_as(users(:two))

      get game_url(@game)

      assert_select "#game-over .title", text: I18n.t("games.game_over.ended_title")
      assert_select "#table-menu", count: 0
    end
  end
end
