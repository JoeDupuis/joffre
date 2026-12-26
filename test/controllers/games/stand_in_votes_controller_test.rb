require "test_helper"

module Games
  class StandInVotesControllerTest < ActionDispatch::IntegrationTest
    setup do
      @game = games(:playing_game)
      @host = players(:playing_game_player_one)
      @game.update_columns(turn_started_at: 6.minutes.ago)
      sign_in_as(users(:two))
    end

    test "two of the three others bring in a bot for the host" do
      post game_stand_in_vote_url(@game), params: { player_id: @host.id }
      assert_redirected_to @game
      assert_not @host.reload.away?

      sign_in_as(users(:no_friends))
      get game_url(@game)
      assert_select ".you-strip .back-form[action='#{game_stand_in_vote_path(@game)}']"

      post game_stand_in_vote_url(@game), params: { player_id: @host.id }
      assert_predicate @host.reload, :away?
    end

    test "a player can take back their vote" do
      players(:playing_game_player_two).update!(voted_for_stand_in: true)

      delete game_stand_in_vote_url(@game)

      assert_redirected_to @game
      assert_equal 0, @game.stand_in_votes
    end

    test "someone outside the game cannot vote" do
      sign_in_as(users(:stranger_two))

      post game_stand_in_vote_url(@game), params: { player_id: @host.id }

      assert_redirected_to games_path
      assert_equal 0, @game.stand_in_votes
    end

    test "a vote from an old screen changes nothing" do
      post game_stand_in_vote_url(@game), params: { player_id: players(:playing_game_player_three).id }

      assert_redirected_to @game
      assert_not_nil flash[:alert]
      assert_equal 0, @game.stand_in_votes
    end

    test "the menu offers the vote to the others only, and not with a time limit" do
      form = ".stuck form[action='#{game_stand_in_vote_path(@game)}']"
      get game_url(@game)
      assert_select form

      @game.update!(turn_limit: :slow)
      get game_url(@game)
      assert_select form, count: 0

      @game.update!(turn_limit: :unlimited)
      sign_in_as(users(:one))
      get game_url(@game)
      assert_select form, count: 0
    end

    test "the menu says when the vote opens" do
      @game.update_columns(turn_started_at: 1.minute.ago)
      get game_url(@game)

      assert_select ".stand-in [data-later-target=before]:not([hidden])"
      assert_select ".stand-in [data-later-target=after][hidden]"
    end
  end
end
