require "test_helper"

class ReplayTest < ActiveSupport::TestCase
  setup do
    @game = games(:playing_game)
    @you = players(:playing_game_player_one)
  end

  test "opens on the current table when there is nothing to catch up on" do
    assert_not Replay.new(@game, @you).opening_table.past?

    play(1)
    assert_not replay.opening_table.past?
  end

  test "opens where the player left off and plays the rest in order" do
    play(3)
    table = replay.opening_table

    assert_predicate table, :past?
    assert_equal 1, table.move.number
    assert_equal [ 2 ], replay.tables_after(1).map { |past| past.move.number }
    assert_equal 3, replay.current_table.move.number
  end

  test "never replays more than the limit" do
    play(32)
    @you.update_columns(seen_move: 0)

    assert_equal @game.moves.maximum(:number) - Replay::LIMIT, replay.opening_table.move.number
    assert_equal Replay::LIMIT, replay.tables_after(0).size
  end

  test "can go back to your own last move" do
    assert_not_predicate replay, :anything_since_your_move?

    play(1)
    assert_not_predicate replay, :anything_since_your_move?

    play(2)
    assert_predicate replay, :anything_since_your_move?
    assert_equal [ 1, 2 ], replay.tables_since_your_move.map { |past| past.move.number }
  end

  test "a new player in a seat starts from now" do
    friend = users(:stranger_two)
    Friendship.create!(user: @game.owner, friend:, pending: false)
    play(3)
    seat = players(:playing_game_player_four)
    seat.update_columns(cleared_move: 3)
    @game.replace_player!(seat, friend)

    assert_equal [ 3, 0 ], [ seat.reload.seen_move, seat.cleared_move ]
  end

  test "a past table matches what the table showed at the time" do
    seen = 40.times.map do
      break_early = @game.reload.over?
      next if break_early

      @game.playing? ? play(1) : bid
      [ @game.moves.maximum(:number), look(GameTable.new(Game.find(@game.id), @you.reload)) ]
    end

    seen.compact.each do |number, table|
      assert_equal table, look(PastTable.new(@game.reload, @you.reload, @game.moves.find_by!(number:)))
    end
  end

  test "the replay shows the dealer who matched the bid as the high bidder" do
    @game = games(:bidding_game)
    @game.update!(dealer_can_match: true)
    @game.place_bid!(player: @game.current_bidder, amount: 7)
    2.times { @game.place_bid!(player: @game.current_bidder, amount: nil) }
    @game.place_bid!(player: @game.dealer, amount: 7)

    past = PastTable.new(@game, @game.dealer, @game.moves.contract.last)
    assert_equal [ @game.dealer, 7 ], [ past.high_bid.player, past.high_bid.amount ]
  end

  test "a past table only holds your own cards" do
    play(2)
    table = PastTable.new(@game, @you, @game.moves.order(:number).last)

    assert_equal [ @you ], table.hand.map(&:player).uniq
    assert_equal 7, table.hand.size
    assert_empty table.playable_card_ids
    assert_not table.your_turn?
  end

  test "with the last trick hidden, a trick you saw leave is never replayed" do
    @game.update!(hide_last_trick: true)
    play(4)
    assert_equal 4, replay.current_table.last_trick.cards.size
    assert_predicate replay, :anything_since_your_move?

    @you.saw!(move: 4, cleared: 4)
    assert_nil replay.current_table.last_trick
    assert_not_predicate replay, :anything_since_your_move?

    play(2)
    @you.saw!(move: 6)
    assert_equal [ 5 ], replay.tables_since_your_move.map { |past| past.move.number }
    assert_equal [ 5 ], replay.all_tables_after(0).map { |past| past.move.number }
    assert_equal [ nil, nil ], [ replay.current_table.last_trick, replay.current_table.previous_trick ]
  end

  test "with the last trick hidden, tricks played while you were away are still shown once" do
    @game.update!(hide_last_trick: true)
    play(9)
    @you.update_columns(seen_move: 3, cleared_move: 0)

    assert_equal 3, replay.opening_table.move.number
    tables = replay.tables_after(3)
    assert_equal [ 4, 5, 6, 7, 8 ], tables.map { |past| past.move.number }
    assert_equal [ 4, 8 ], tables.select(&:last_trick).map { |past| past.move.number }
    assert_empty tables.filter_map(&:previous_trick)
  end

  test "with the last trick hidden, a trick you jumped over can still be watched" do
    @game.update!(hide_last_trick: true)
    play(6)
    @you.saw!(move: 6)

    assert_includes replay.tables_since_your_move.map { |past| past.move.number }, 4

    @you.saw!(move: 6, cleared: 4)
    assert_equal [ 5 ], replay.tables_since_your_move.map { |past| past.move.number }
  end

  test "with the last trick hidden, the hand result doesn't show the final trick" do
    @game.update!(hide_last_trick: true)
    play(32)

    assert_predicate replay.current_table, :bidding?
    assert_nil replay.current_table.last_trick
    assert_nil PastTable.new(@game, @you, @game.moves.deal.last).last_trick
  end

  private

  def replay
    Replay.new(@game.reload, @you.reload)
  end

  def play(count)
    count.times { @game.play_card!(@game.reload.active_player.playable_cards.first) }
  end

  def bid
    @game.place_bid!(player: @game.current_bidder, amount: @game.highest_bid ? nil : 7)
  end

  def look(table)
    {
      bidding: table.bidding?,
      dealer: table.game.players.find { |player| table.dealer?(player) }&.id,
      hand_number: table.hand_number,
      active: table.active_player&.id,
      trump: table.trump,
      scores: [ 1, 2 ].map { |team| table.score(team) },
      points: [ 1, 2 ].map { |team| table.round_points(team) },
      hand: faces(table.hand),
      left: table.seats.map { |seat| table.cards_left(seat.player) },
      bids: table.seats.map { |seat| table.bid_for(seat.player)&.amount },
      high_bid: table.high_bid && [ table.high_bid.player.id, table.high_bid.amount ],
      trick: faces(table.current_trick_cards),
      trick_number: table.trick_number,
      last_trick: trick(table.last_trick),
      previous_trick: trick(table.previous_trick),
      result: table.show_last_round?
    }
  end

  def faces(cards)
    cards.map { |card| [ card.player.id, card.suite, card.rank ] }
  end

  def trick(summary)
    summary && [ summary.winner.id, summary.value, faces(summary.cards) ]
  end
end
