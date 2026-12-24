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

  test "a past table only holds your own cards" do
    play(2)
    table = PastTable.new(@game, @you, @game.moves.order(:number).last)

    assert_equal [ @you ], table.hand.map(&:player).uniq
    assert_equal 7, table.hand.size
    assert_empty table.playable_card_ids
    assert_not table.your_turn?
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
