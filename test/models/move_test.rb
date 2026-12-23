require "test_helper"

class MoveTest < ActiveSupport::TestCase
  test "starting a game records the deal" do
    game = games(:full_game)
    game.update!(status: :bidding)

    assert_equal [ "deal" ], game.moves.map(&:kind)
    assert_equal [ 8 ], game.moves.sole.state["hands"].values.map(&:size).uniq
  end

  test "each bid is a move, and the end of the bidding is another" do
    game = games(:bidding_game)
    bidders = 4.times.map do |index|
      game.reload.current_bidder.tap { |bidder| game.place_bid!(player: bidder, amount: (7 if index.zero?)) }
    end

    moves = game.moves.order(:number)
    assert_equal %w[bid bid bid bid contract], moves.map(&:kind)
    assert_equal bidders, moves.first(4).map(&:player)
    assert_equal [ 7, nil, nil, nil ], moves.first(4).map(&:bid_amount)
    assert_nil moves[3].state["turn_id"]
    assert_equal bidders.first.id, moves.last.state["turn_id"]
  end

  test "a bid of twelve ends the bidding at once" do
    game = games(:bidding_game)
    game.place_bid!(player: game.current_bidder, amount: 12)

    assert_equal %w[bid contract], game.moves.order(:number).map(&:kind)
    assert_nil game.moves.order(:number).first.state["turn_id"]
  end

  test "an invalid bid is not a move" do
    game = games(:bidding_game)
    game.place_bid!(player: game.current_bidder, amount: 3)

    assert_empty game.moves
  end

  test "everyone passing records the new deal" do
    game = games(:bidding_game)
    game.update!(all_players_pass_strategy: :move_dealer)
    dealer = game.dealer
    4.times { game.place_bid!(player: game.reload.current_bidder, amount: nil) }

    moves = game.moves.order(:number)
    assert_equal %w[bid bid bid bid redeal], moves.map(&:kind)
    assert_equal dealer.id, moves[3].state["dealer_id"]
    assert_not_equal dealer.id, moves[4].state["dealer_id"]
    assert_equal 4, moves[3].state["bids"].size
    assert_empty moves[4].state["bids"]
  end

  test "remembers the card, the trick and who took it" do
    game = games(:playing_game)
    played = 4.times.map { play_next(game) }

    moves = game.moves.order(:number)
    assert_equal played.map { |card| [ card.suite, card.rank ] }, moves.map { |move| [ move.played_card.suite, move.played_card.rank ] }
    assert_equal [ false, false, false, true ], moves.map(&:takes_trick?)
    assert_equal game.last_completed_trick.winner_id, moves.last.state["last_trick"]["winner_id"]
    assert_operator moves.last.hold, :>, moves.first.hold
  end

  test "keeps the final trick of a hand before the next deal" do
    game = games(:playing_game)
    32.times { play_next(game) }

    last_card, deal = game.moves.order(:number).last(2)
    assert_equal %w[card deal], [ last_card.kind, deal.kind ]
    assert_equal "playing", last_card.state["status"]
    assert_equal 4, last_card.state["last_trick"]["cards"].size
    assert_empty last_card.state["hands"]
    assert_nil last_card.state["turn_id"]
    assert_equal Move::LAST_TRICK_HOLD, last_card.hold
    assert_equal "bidding", deal.state["status"]
    assert_equal 2, deal.state["hand_number"]
  end

  test "keeps the final trick of the game before the result" do
    game = games(:playing_game)
    game.update!(max_score: 1)
    32.times { play_next(game) }

    assert_predicate game, :done?
    assert_equal %w[card over], game.moves.order(:number).last(2).map(&:kind)
  end

  test "marks the player who moved as up to date" do
    game = games(:playing_game)
    player = game.active_player
    play_next(game)

    assert_equal 1, player.reload.seen_move
    assert_equal [ 0 ], game.players.where.not(id: player.id).pluck(:seen_move).uniq
  end

  test "drops old moves" do
    game = games(:playing_game)
    game.moves.create!(number: 1, kind: :deal, state: {})
    game.moves.create!(number: Move::KEPT, kind: :deal, state: {})
    play_next(game)

    assert_equal [ Move::KEPT, Move::KEPT + 1 ], game.moves.order(:number).pluck(:number)
  end

  test "a failing broadcast does not undo the move" do
    game = games(:playing_game)
    card = game.active_player.playable_cards.first
    game.define_singleton_method(:broadcast_refresh) { raise "cable is down" }

    assert_error_reported(RuntimeError) { game.play_card!(card) }
    assert_predicate card.reload.trick_id, :present?
  end

  test "deleting a game deletes its moves" do
    game = games(:playing_game)
    play_next(game)

    assert_difference("Move.count", -1) { game.destroy! }
  end

  private

  def play_next(game)
    card = game.reload.active_player.playable_cards.first
    game.play_card!(card)
  end
end
