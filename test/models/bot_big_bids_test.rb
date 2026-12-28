require "test_helper"

class BotBigBidsTest < ActiveSupport::TestCase
  RED, BROWN, GREEN, BLUE = 24, 16, 8, 0

  test "Fernande does not bid 12 on a weak hand" do
    weak = [ BLUE + 2, GREEN + 1, GREEN + 2, RED + 2, RED + 3, RED + 4, RED + 5, RED + 6 ]

    20.times { |seed| assert_not_equal 12, brain(weak, seed:).bid }
  end

  test "Fernande bids 12 on a hand with a real chance, but the steady bot does not" do
    great = [ BLUE + 7, BROWN + 0, BROWN + 7, RED + 0, RED + 4, RED + 5, RED + 6, RED + 7 ]

    5.times do |seed|
      assert_equal 12, brain(great, seed:).bid
      assert_not_equal 12, brain(great, seed:, style: :steady).bid
    end
  end

  test "Fernande does not take a bid from the partner to go for 12" do
    great = [ BLUE + 7, BROWN + 0, BROWN + 7, RED + 0, RED + 4, RED + 5, RED + 6, RED + 7 ]
    brain = brain(great, bids: [ nil, 7, nil ], bid: 7, declarer: 2, dealer: 0, seat: 0)

    assert_not brain.send(:goes_for_everything?, [ nil, 8, 9, 10, 11, 12 ])
  end

  private

  def brain(hand, seed: 1, style: :all_in, **options)
    view = Bot::View.new(seat: 0, hand: hand.sum { |card| 1 << card }, dealer: 3, bids: [], scores: [ 0, 0 ], max_score: 41, dealer_must_bid: true, **options)
    Bot::Brain.new(view, level: Bot::Level[Bot::Style[style].level], style: Bot::Style[style], random: Random.new(seed))
  end
end
