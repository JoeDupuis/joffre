require "test_helper"

class BotTrumpsTest < ActiveSupport::TestCase
  RED, BROWN, GREEN, BLUE = 24, 16, 8, 0
  FIRST_TRICK = [ 3, [ GREEN + 7, BROWN + 6, GREEN + 3, BROWN + 0 ] ].freeze
  HAND = [ GREEN + 1, GREEN + 4, BROWN + 2, BROWN + 5, BROWN + 7, RED + 2, RED + 6 ].freeze

  test "no bot trumps the partner's card when nobody else can beat it" do
    every_bot { |style, seed| assert_not_equal GREEN, suit(brain(style, seed, hand: HAND, trick: [ BLUE + 7, BLUE + 1 ], leader: 3).card) }
  end

  test "a bot that remembers does not lead trump when only the partner may have some" do
    hand = HAND - [ GREEN + 1 ]
    tricks = [ FIRST_TRICK, [ 3, [ BLUE + 7, BLUE + 1, GREEN + 1, BLUE + 0 ] ] ]

    every_bot do |style, seed|
      next if Bot::Style[style].memory < tricks.size

      assert_not_equal GREEN, suit(brain(style, seed, hand:, tricks:, leader: 1).card)
    end
  end

  test "a bot may trump when an opponent can still take the trick" do
    assert_equal 0, wasted(trick: [ BLUE + 5, BLUE + 1 ])
    assert_equal 0, wasted(trick: [ BLUE + 7, BLUE + 1 ], tricks: [ [ 3, [ GREEN + 7, BROWN + 6, GREEN + 3, GREEN + 0 ] ] ])
  end

  test "a bot may trump an opponent's trick" do
    assert_equal 0, wasted(trick: [ BLUE + 6, BLUE + 7 ])
  end

  test "a bot plays trump when it has nothing else but zeros" do
    assert_equal 0, wasted(hand: [ GREEN + 1, GREEN + 4, RED + 0 ], trick: [ BLUE + 7, BLUE + 1 ])
  end

  test "a bot may trump rather than throw a card nobody can beat" do
    assert_equal 0, wasted(hand: [ GREEN + 1, GREEN + 4, RED + 7 ], trick: [ BLUE + 7, BLUE + 1 ])
  end

  test "a bot may lead the highest trump left" do
    assert_equal 1 << (GREEN + 4), wasted(hand: [ GREEN + 4, GREEN + 6, BROWN + 2 ], leader: 1)
  end

  test "a trick is sure when the partner is ahead and the bot plays last" do
    assert_equal (1 << (GREEN + 1)) | (1 << (GREEN + 4)), wasted(trick: [ BLUE + 1, BLUE + 5, BLUE + 2 ], leader: 2)
  end

  private

  def wasted(hand: HAND, leader: 3, **options)
    brain(:steady, 1, hand:, leader:, **options).send(:wasted_trumps)
  end

  def brain(style, seed, hand:, tricks: [ FIRST_TRICK ], **options)
    view = Bot::View.new(seat: 1, hand: hand.sum { |card| 1 << card }, bid: 7, declarer: 3, dealer: 3, bids: [ 6, nil, nil, 7 ], tricks:, dealer_must_bid: true, max_score: 41, scores: [ 20, 10 ], memory: Bot::Style[style].memory, **options)
    Bot::Brain.new(view, level: Bot::Level[Bot::Style[style].level], style: Bot::Style[style], random: Random.new(seed))
  end

  def suit(card)
    card & ~7
  end

  def every_bot
    Bot::Style::ALL.each_key { |style| 3.times { |seed| yield style, seed } }
  end
end
