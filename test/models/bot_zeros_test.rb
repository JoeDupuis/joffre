require "test_helper"

class BotZerosTest < ActiveSupport::TestCase
  RED, BROWN, GREEN, BLUE = 24, 16, 8, 0
  JOFFRE = Bot::Deal::JOFFRE
  KAISER = Bot::Deal::KAISER

  test "no bot leads the red zero with another card in hand" do
    view = view(hand: [ JOFFRE, GREEN + 1, BLUE + 2 ], tricks: five_tricks, leader: 0)

    every_bot { |bot| assert_not_equal JOFFRE, bot.(view) }
  end

  test "the red zero may be led when nothing left can beat it" do
    red = (1..7).map { |rank| RED + rank }
    rest = (1..7).flat_map { |rank| [ GREEN + rank, BROWN + rank, BLUE + rank ] }
    tricks = red.each_with_index.map { |card, index| [ 0, [ card, *rest.shift(3) ] ] }.first(7)
    lonely = Bot::View.new(seat: 0, hand: bits([ JOFFRE, KAISER ]), bid: 6, declarer: 0, dealer: 3, bids: [ 6, nil, nil, nil ], tricks: tricks.first(6), leader: 0)
    assert_not brain(lonely).send(:unbeatable?, JOFFRE)

    lonely = Bot::View.new(seat: 0, hand: bits([ JOFFRE ]), bid: 6, declarer: 0, dealer: 3, bids: [ 6, nil, nil, nil ], tricks:, leader: 0)
    assert brain(lonely).send(:unbeatable?, JOFFRE)
  end

  test "refusing one zero leaves the other one in the running" do
    brain = brain(view(hand: [ JOFFRE, KAISER, BLUE + 2 ], tricks: five_tricks, leader: 0))
    brain.define_singleton_method(:card_values) { { JOFFRE => 6.0, KAISER => 5.0, BLUE + 2 => 1.0 } }
    brain.define_singleton_method(:well_placed?) { |zero| zero == KAISER }

    assert_equal KAISER, brain.card
  end

  test "a trick the other team has won never gets the red zero" do
    view = view(hand: [ JOFFRE, BLUE + 2, BLUE + 3 ], tricks: five_tricks, leader: 1, trick: [ GREEN + 7, GREEN + 4, GREEN + 5 ])

    every_bot { |bot| assert_not_equal JOFFRE, bot.(view) }
  end

  test "a trick the partner has won gets the red zero" do
    view = view(hand: [ JOFFRE, BLUE + 2, BLUE + 3 ], tricks: five_tricks, leader: 1, trick: [ GREEN + 4, GREEN + 7, GREEN + 5 ])

    assert_equal JOFFRE, brain(view).card
  end

  test "a trick the partner has won never gets the brown zero" do
    view = view(hand: [ KAISER, BLUE + 2, BLUE + 3 ], tricks: five_tricks, leader: 1, trick: [ GREEN + 4, GREEN + 7, GREEN + 5 ])

    every_bot { |bot| assert_not_equal KAISER, bot.(view) }
  end

  test "a forgetful bot forgets small cards and who ran out of a colour, but not zeros or trumps" do
    tricks = [
      [ 0, [ RED + 7, RED + 1, RED + 6, RED + 2 ] ],
      [ 0, [ GREEN + 7, GREEN + 1, JOFFRE, GREEN + 2 ] ],
      [ 0, [ BLUE + 7, BLUE + 1, BLUE + 6, BLUE + 2 ] ]
    ]
    sharp, forgetful = [ 8, 1 ].map { |memory| Bot::View.new(seat: 0, hand: bits((1..5).map { |rank| BROWN + rank }), bid: 7, declarer: 0, dealer: 3, bids: [ 7, nil, nil, nil ], tricks:, leader: 0, memory:) }

    assert sharp.voids[2][GREEN >> 3]
    assert_not forgetful.voids[2][GREEN >> 3]
    assert_equal 0, sharp.unseen & bits([ GREEN + 7, JOFFRE, RED + 7, BLUE + 7 ])
    assert_equal bits([ GREEN + 7 ]), forgetful.unseen & bits([ GREEN + 7, JOFFRE, RED + 7, BLUE + 7 ])

    20.times do |seed|
      hands = forgetful.guess(Random.new(seed))
      assert_equal [ 5 ] * 4, hands.map { |hand| hand.digits(2).sum }
      assert_equal 5 * 4, hands.reduce(:|).digits(2).sum
      assert_equal bits([ KAISER ] + (3..5).map { |rank| RED + rank }), hands.drop(1).reduce(:|) & bits([ KAISER, JOFFRE ] + (1..7).map { |rank| RED + rank })
    end
  end

  test "the brown zero may take back a trick with the red zero" do
    view = Bot::View.new(seat: 0, hand: bits([ KAISER, RED + 2, RED + 3 ]), bid: 6, declarer: 0, dealer: 3, bids: [ 6, nil, nil, nil ], leader: 1, trick: [ GREEN + 7, GREEN + 4, JOFFRE ],
      tricks: [
        [ 0, [ BROWN + 7, BROWN + 1, BROWN + 6, BROWN + 2 ] ],
        [ 0, [ BROWN + 5, BROWN + 3, BLUE + 0, BROWN + 4 ] ],
        [ 0, [ BLUE + 7, BLUE + 1, BLUE + 6, BLUE + 5 ] ],
        [ 0, [ RED + 7, RED + 1, GREEN + 1, RED + 4 ] ],
        [ 0, [ GREEN + 6, GREEN + 2, GREEN + 0, GREEN + 3 ] ]
      ])

    assert_equal KAISER, brain(view).card
  end

  test "a forgetful bot does not get stuck when nobody else has a colour" do
    tricks = [
      [ 0, [ RED + 7, RED + 1, RED + 2, RED + 3 ] ],
      [ 0, [ GREEN + 7, GREEN + 1, GREEN + 6, GREEN + 2 ] ],
      [ 0, [ GREEN + 5, BLUE + 1, BLUE + 2, BLUE + 3 ] ]
    ]
    view = Bot::View.new(seat: 0, hand: bits([ GREEN + 0, GREEN + 3, GREEN + 4, BROWN + 1, BROWN + 2 ]), bid: 6, declarer: 0, dealer: 3, bids: [ 6, nil, nil, nil ], tricks:, leader: 0, memory: 1)
    view.define_singleton_method(:squeeze_guess) { |_| raise "stuck" }

    50.times { |seed| assert_equal [ 5 ] * 4, view.guess(Random.new(seed)).map { |hand| hand.digits(2).sum } }
  end

  test "imagined hands stay the same after weighing a zero" do
    view = view(hand: [ JOFFRE, BLUE + 2, BLUE + 3 ], tricks: five_tricks, leader: 1, trick: [ GREEN + 4 ])
    brain = brain(view)
    hands = view.guess(Random.new(1))
    kept = hands.dup
    brain.define_singleton_method(:worlds) { |count| Array.new(count) { hands } }

    assert_includes [ 0.0, 1.0 ], brain.send(:chance_to_take, JOFFRE)
    assert_equal kept, hands
  end

  test "each bot has its own memory" do
    memories = %i[ steady doubter gambler sitter ].map { |name| Bot::Style[name].memory }

    assert_equal [ 8, 3, 3, 1 ], memories
  end

  private

  def five_tricks
    [
      [ 0, [ BROWN + 7, BROWN + 1, BROWN + 6, BROWN + 2 ] ],
      [ 0, [ BROWN + 5, BROWN + 3, GREEN + 6, BROWN + 4 ] ],
      [ 0, [ RED + 7, RED + 1, RED + 2, RED + 3 ] ],
      [ 0, [ BLUE + 7, BLUE + 1, BLUE + 6, BLUE + 5 ] ],
      [ 0, [ GREEN + 3, GREEN + 2, GREEN + 0, BLUE + 4 ] ]
    ]
  end

  def view(hand:, **options)
    Bot::View.new(seat: 0, hand: bits(hand), bid: 6, declarer: 0, dealer: 3, bids: [ 6, nil, nil, nil ], **options)
  end

  def bits(cards)
    cards.sum { |card| 1 << card }
  end

  def brain(view, style = :steady, seed = 1)
    Bot::Brain.new(view, level: Bot::Level[Bot::Style[style].level], style: Bot::Style[style], random: Random.new(seed))
  end

  def every_bot
    Bot::STYLES.each_value { |style| 3.times { |seed| yield ->(view) { brain(view, style, seed).card } } }
  end
end
