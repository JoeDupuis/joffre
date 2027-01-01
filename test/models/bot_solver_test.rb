require "test_helper"

class BotSolverTest < ActiveSupport::TestCase
  test "gives the same values as trying every card" do
    skip "no C compiler here" unless Bot::Solver.available?

    random = Random.new(1)
    20.times do
      cards = (0...32).to_a.sample(12, random:)
      hands = cards.each_slice(3).map { |hand| hand.sum { |card| 1 << card } }
      leader = random.rand(4)
      trump = random.rand(4)
      deal = Bot::Deal.new(hands: hands.dup, leader:, trump:)

      assert_equal every_card(deal), Bot::Solver.values(trump:, leader:, trick: [], hands:)
    end
  end

  private

  def every_card(deal)
    (0...32).select { |card| deal.legal[card] == 1 }.to_h { |card| [ card, best(deal.dup.play(card)) ] }
  end

  def best(deal)
    return deal.points[1] if deal.finished?

    every_card(deal).values.minmax[deal.seat & 1]
  end
end
