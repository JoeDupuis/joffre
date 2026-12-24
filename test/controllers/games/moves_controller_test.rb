require "test_helper"

module Games
  class MovesControllerTest < ActionDispatch::IntegrationTest
    setup do
      @game = games(:playing_game)
      sign_in_as(users(:one))
    end

    test "returns each missed move and then the current table" do
      play(4)

      get game_moves_url(@game, after: 1)

      assert_response :success
      assert_equal [ [ "2", "true" ], [ "3", "true" ], [ "4", "false" ] ], templates.map { |template| [ template["data-move"], template["data-past"] ] }
      assert_equal 1, css_select(".won-flash").size
      assert_equal 1, css_select("#table-menu").size
      assert templates.all? { |template| template["data-caption"].present? }
    end

    test "returns only the current table when there is nothing new" do
      play(2)

      get game_moves_url(@game, after: 2)

      assert_equal [ "2" ], templates.map { |template| template["data-move"] }
    end

    test "goes back to your own last move when asked to play it again" do
      play(3)

      get game_moves_url(@game, again: 1)

      assert_equal %w[1 2 3], templates.map { |template| template["data-move"] }
    end

    test "a player who loses their seat while the page loads gets no table" do
      seat = players(:playing_game_player_one)
      calls = 0
      original = Game.method(:find)
      Game.define_singleton_method(:find) do |*args|
        seat.update!(user: User.find_by!(name: "Stranger Two")) if (calls += 1) == 2
        original.call(*args)
      end

      get game_moves_url(@game, after: 0)

      assert_response :not_found
    ensure
      Game.singleton_class.remove_method(:find)
    end

    test "works for a game with no recorded moves" do
      get game_moves_url(@game, after: 0)

      assert_response :success
      assert_equal [ "0" ], templates.map { |template| template["data-move"] }
    end

    test "describes a whole hand in both languages" do
      play(32)
      game_captions = %i[en fr].map do |locale|
        users(:one).update!(locale:)
        get game_moves_url(@game, after: 0)
        templates.map { |template| template["data-caption"] }
      end

      assert_equal "Hand 2 is dealt", game_captions.first.last
      assert_equal "Main 2 distribuée", game_captions.last.last
      assert_match(/takes? it\.\z/, game_captions.first[-2])
    end

    test "starts over when the game moves while the table is being drawn" do
      play(1)
      game = @game
      draws = 0
      original = Replay.instance_method(:current_table)
      Replay.define_method(:current_table) do
        original.bind_call(self).tap do
          draws += 1
          game.play_card!(game.reload.active_player.playable_cards.first) if draws == 1
        end
      end

      get game_moves_url(@game, after: 1)

      assert_equal 2, draws
      assert_equal [ "2" ], templates.map { |template| template["data-move"] }
      assert_select ".trick > .slot.-filled", 2
    ensure
      Replay.define_method(:current_table, original)
    end

    test "is only for the players" do
      sign_in_as(users(:stranger_two))

      get game_moves_url(@game)

      assert_response :not_found
    end

    test "sightings only move forward and never past the last move" do
      play(3)
      you = players(:playing_game_player_one)

      post game_sighting_url(@game), params: { move: 2 }
      assert_response :no_content
      assert_equal 2, you.reload.seen_move

      post game_sighting_url(@game), params: { move: 1 }
      assert_equal 2, you.reload.seen_move

      post game_sighting_url(@game), params: { move: 99 }
      assert_equal 3, you.reload.seen_move
    end

    test "leaves out what another screen already showed" do
      play(6)
      players(:playing_game_player_one).update_columns(seen_move: 5)

      get game_moves_url(@game, after: 1)

      assert_equal [ [ "5", "true" ], [ "6", "false" ] ], templates.map { |template| [ template["data-move"], template["data-seen"] ] }
    end

    test "watching again is not cut short by what was already seen" do
      play(4)
      players(:playing_game_player_one).update_columns(seen_move: 4)

      get game_moves_url(@game, after: 2, again: 1)

      assert_equal [ [ "3", "false" ], [ "4", "false" ] ], templates.map { |template| [ template["data-move"], template["data-seen"] ] }
    end

    test "a sighting tells your other screens once" do
      play(3)
      you = players(:playing_game_player_one)

      assert_turbo_stream_broadcasts([ you, :sightings ], count: 1) do
        2.times { post game_sighting_url(@game), params: { move: 3, cleared: 3 } }
      end
      assert_equal [ 3, 3 ], [ you.reload.seen_move, you.cleared_move ]
      stream = capture_turbo_stream_broadcasts([ you, :sightings ]).last
      assert_equal [ "seen", "3", "3" ], [ stream["action"], stream["move"], stream["cleared"] ]
    end

    test "a hand result closed on another screen stays closed" do
      play(32)
      get game_moves_url(@game, after: 32)
      assert_equal "false", css_select("#round-result").last["data-round-result-read-value"]

      post game_sighting_url(@game), params: { move: 33, cleared: 33 }
      get game_moves_url(@game, after: 33)
      assert_equal "true", css_select("#round-result").last["data-round-result-read-value"]
    end

    test "plays answer without a page when asked for JSON" do
      card = players(:playing_game_player_one).playable_cards.first

      post game_plays_url(@game), params: { play: { card_id: card.id } }, as: :json
      assert_response :no_content

      post game_plays_url(@game), params: { play: { card_id: card.id } }, as: :json
      assert_response :unprocessable_entity
      assert_match "not your turn", CGI.unescapeHTML(response.parsed_body["message"])
    end

    test "bids answer without a page when asked for JSON" do
      game = games(:bidding_game)
      bidder = game.current_bidder
      sign_in_as(bidder.user)

      post game_bids_url(game), params: { bid: { amount: 7 } }, as: :json
      assert_response :no_content

      post game_bids_url(game), params: { bid: { amount: 8 } }, as: :json
      assert_response :unprocessable_entity
      assert_match "flash-alert", response.parsed_body["message"]
    end

    private

    def templates
      css_select("template").select { |template| template["data-move"] }
    end

    def play(count)
      count.times { @game.play_card!(@game.reload.active_player.playable_cards.first) }
    end
  end
end
