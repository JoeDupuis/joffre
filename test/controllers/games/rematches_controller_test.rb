require "test_helper"

module Games
  class RematchesControllerTest < ActionDispatch::IntegrationTest
    setup do
      @game = games(:playing_game)
      @game.update!(status: :done, minimum_bid: 5, max_score: 52, insult_penalty: true, password: "secret")
      players(:playing_game_player_one).update!(dealer: false)
      players(:playing_game_player_two).update!(dealer: true)
    end

    test "starts a rematch with the same table and rules" do
      sign_in_as(users(:two))

      assert_difference("Game.count", 1) { post game_rematch_url(@game) }

      rematch = @game.reload.rematch
      assert_redirected_to rematch
      assert_predicate rematch, :pending?
      assert_equal @game.slice(*Game::RULES, :name, :password_digest), rematch.slice(*Game::RULES, :name, :password_digest)
      assert_equal @game.players.map { |player| [ player.user_id, player.team ] }.sort, rematch.players.map { |player| [ player.user_id, player.team ] }.sort
      assert_equal users(:two), rematch.owner
      assert_equal users(:two), rematch.dealer.user

      rematch.update!(status: :bidding)
      assert_equal @game.ordered_players(@game.dealer).map(&:user_id), rematch.ordered_players(rematch.dealer).map(&:user_id)
    end

    test "a second player joins the same rematch" do
      rematch = @game.rematch!(users(:one))
      sign_in_as(users(:two))

      assert_no_difference("Game.count") { post game_rematch_url(@game) }

      assert_redirected_to rematch
      get game_url(@game)
      assert_select "#game-over a[href='#{game_path(rematch)}']"
    end

    test "invites the others" do
      assert_enqueued_jobs(3, only: GameInviteNotificationJob) { @game.rematch!(users(:one)) }
    end

    test "the rematch can be deleted before it starts" do
      rematch = @game.rematch!(users(:one))

      rematch.destroy!

      assert_nil @game.reload.rematch
    end

    test "no rematch while the game is on" do
      @game.update_column(:status, Game.statuses[:playing])
      sign_in_as(users(:one))

      assert_no_difference("Game.count") { post game_rematch_url(@game) }

      assert_redirected_to games_url
    end

    test "outsiders cannot start a rematch" do
      sign_in_as(users(:stranger_two))

      assert_no_difference("Game.count") { post game_rematch_url(@game) }
    end
  end
end
