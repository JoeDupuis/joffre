require "test_helper"

class BotSolverTest < ActiveSupport::TestCase
  GREEN = 1
  HAND = [ 9, 12, 18, 21, 23, 26, 30 ]
  OTHERS = [ [ 5, 31, 28, 24, 4, 17 ], [ 0, 19, 20, 2, 25, 6, 29 ], [ 8, 10, 13, 14, 3, 27 ] ]

  test "every card is worth all twelve points when the partner's blue 7 cannot be beaten" do
    values = Bot::Solver.values(trump: GREEN, leader: 3, trick: [ 7, 1 ], hands: hands)

    assert_equal HAND.sort, values.keys.sort
    assert_equal [ 12 ], values.values.uniq
  end

  test "with nothing to gain the exact bot keeps its trump and throws its lowest side card" do
    view = Bot::View.new(seat: 1, hand: bits(HAND), tricks: [ [ 3, [ 15, 22, 11, 16 ] ] ], trick: [ 7, 1 ], leader: 3, bid: 7, declarer: 3, dealer: 3,
      bids: [ 6, nil, nil, 7 ], scores: [ 20, 10 ], max_score: 41, dealer_must_bid: true)

    4.times { |seed| assert_equal 18, Bot::Brain.new(view, level: Bot::Level[:exact], random: Random.new(seed)).card }
  end

  test "the last trick goes to the highest card of the suit led" do
    values = Bot::Solver.values(trump: 0, leader: 0, trick: [], hands: [ bits([ 9 ]), bits([ 10 ]), bits([ 11 ]), bits([ 12 ]) ])

    assert_equal({ 9 => 1 }, values)
  end

  private

  def hands
    [ bits(OTHERS[0]), bits(HAND), bits(OTHERS[1]), bits(OTHERS[2]) ]
  end

  def bits(cards)
    cards.sum { |card| 1 << card }
  end
end
