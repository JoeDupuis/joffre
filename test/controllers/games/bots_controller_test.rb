require "test_helper"

module Games
  class BotsControllerTest < ActionDispatch::IntegrationTest
    include ActiveJob::TestHelper

    setup { @game = games(:one) }

    test "the owner adds one bot" do
      sign_in_as(users(:one))

      assert_difference("@game.players.count", 1) { post game_bots_url(@game) }

      assert_redirected_to @game
      assert_equal "Bots added.", flash[:notice]
      assert_predicate @game.players.last.user, :bot?
    end

    test "the owner fills the table and can start with balanced teams" do
      sign_in_as(users(:one))

      post game_bots_url(@game), params: { fill: true }

      assert_equal 4, @game.players.count
      assert_predicate @game, :teams_balanced?
      get game_url(@game)
      assert_select "button:not([disabled])", text: "Start Game"
    end

    test "a full table takes no more bots" do
      sign_in_as(users(:one))
      @game.seat_bots!(4)

      assert_no_difference("@game.players.count") { post game_bots_url(@game) }

      assert_equal "No bot could be added. Every seat is taken or has an invite.", flash[:alert]
    end

    test "a started game takes no bots" do
      sign_in_as(users(:one))

      assert_no_difference("Player.count") { post game_bots_url(games(:bidding_game)) }

      assert_not_nil flash[:alert]
    end

    test "only the owner adds bots" do
      sign_in_as(users(:two))

      assert_no_difference("Player.count") { post game_bots_url(@game) }

      assert_response :not_found
      get game_url(@game)
      assert_select "form[action=?]", game_bots_path(@game), count: 0
    end

    test "a bot takes over the seat of a missing player and plays" do
      sign_in_as(users(:one))
      game = games(:bidding_game)
      game.deal_cards!
      player = game.current_bidder

      assert_enqueued_with(job: BotTurnJob, args: [ game ]) do
        post game_replacements_url(game), params: { replacement: { player_id: player.id, user_id: "bot" } }
      end

      assert_predicate player.reload.user, :bot?
    end

    test "bringing in a bot clears earlier votes to end the game" do
      sign_in_as(users(:one))
      game = games(:bidding_game)
      game.deal_cards!
      game.vote_to_end!(users(:one))
      game.vote_to_end!(users(:two))

      post game_replacements_url(game), params: { replacement: { player_id: players(:bidding_game_player_three).id, user_id: "bot" } }

      assert_equal 0, game.end_votes
      assert_predicate game.reload, :bidding?
    end

    test "an owner who gives their seat to a bot hands the game to another person" do
      sign_in_as(users(:one))
      game = games(:bidding_game)
      game.deal_cards!

      post game_replacements_url(game), params: { replacement: { player_id: players(:bidding_game_player_one).id, user_id: "bot" } }

      assert_redirected_to games_path
      assert_predicate game.reload.owner, :present?
      assert_not_predicate game.owner, :bot?
      assert_not_equal users(:one), game.owner
    end

    test "the last person cannot leave the table to bots" do
      sign_in_as(users(:one))
      @game.players.where.not(user: users(:one)).destroy_all
      @game.seat_bots!(3)
      @game.update!(status: :bidding)
      seat = @game.players.find_by!(user: users(:one))

      post game_replacements_url(@game), params: { replacement: { player_id: seat.id, user_id: "bot" } }

      assert_not_nil flash[:alert]
      assert_equal users(:one), seat.reload.user
      get game_url(@game)
      assert_select "option[value=bot]", count: 0
    end
  end
end
