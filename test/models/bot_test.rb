require "test_helper"

class BotTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  RULES = [
    {},
    { all_players_pass_strategy: :move_dealer, minimum_bid: 5 },
    { insult_penalty: true, dealer_can_match: true, bidder_wins_double_finish: true, minimum_bid: 7 }
  ].freeze

  setup do
    @game = Game.create!(name: "Bots", players: [ Player.new(user: users(:one), owner: true, dealer: true) ])
  end

  RULES.each_with_index do |rules, index|
    test "bots finish a game against a simple player with rule set #{index}" do
      @game.update!(max_score: 10, **rules)
      @game.seat_bots!(3)
      perform_enqueued_jobs { @game.update!(status: :bidding) }

      200.times do
        break if @game.reload.over?

        turn = Game.find(@game.id)
        player = turn.turn_player
        assert_not player.user.bot?, "a bot did not take its turn"
        perform_enqueued_jobs { act(turn, player) }
      end

      assert_predicate @game, :done?
    end
  end

  test "a bot decides the same way whatever cards the others hold" do
    game = games(:bidding_game)
    game.deal_cards!
    player = game.current_bidder
    before = Bot::Brain.new(Bot::View.of(game, player), random: Random.new(1)).bid
    others = game.cards.where.not(player:).to_a
    others.zip(others.map(&:player_id).rotate(8)).each { |card, id| card.update_columns(player_id: id) }

    assert_equal [ before ], [ Bot::Brain.new(Bot::View.of(Game.find(game.id), player), random: Random.new(1)).bid ]
  end

  test "guesses respect hand sizes and suits a player has run out of" do
    view = Bot::View.new(
      seat: 0, hand: 0b1111111, bid: 6, declarer: 1, leader: 1,
      tricks: [ [ 1, [ 15, 24, 14, 7 ] ] ]
    )

    20.times do |seed|
      hands = view.guess(Random.new(seed))
      assert_equal [ 7 ] * 4, hands.map { |hand| hand.digits(2).sum }
      assert_equal 0, hands[2] & Bot::Deal::SUIT_MASKS[1]
      assert_equal Bot::Deal::FULL_DECK, hands.sum | [ 15, 24, 14, 7 ].sum { |card| 1 << card }
    end
  end

  test "gives the Joffre to a partner who is winning the last card of a trick" do
    view = Bot::View.new(
      seat: 0, hand: [ 24, 25, 1 ].sum { |card| 1 << card }, bid: 6, declarer: 2, leader: 1, trick: [ 26, 31, 27 ],
      tricks: [ [ 2, [ 15, 14, 2, 13 ] ], [ 2, [ 12, 11, 3, 10 ] ], [ 2, [ 9, 8, 4, 16 ] ], [ 2, [ 23, 22, 5, 17 ] ], [ 2, [ 21, 20, 6, 18 ] ] ]
    )

    assert_equal Bot::Deal::JOFFRE, Bot::Brain.new(view).card
  end

  test "keeps the Joffre away from an opponent who is winning" do
    view = Bot::View.new(
      seat: 0, hand: [ 24, 25, 1 ].sum { |card| 1 << card }, bid: 6, declarer: 2, leader: 1, trick: [ 31, 26, 27 ],
      tricks: [ [ 2, [ 15, 14, 2, 13 ] ], [ 2, [ 12, 11, 3, 10 ] ], [ 2, [ 9, 8, 4, 16 ] ], [ 2, [ 23, 22, 5, 17 ] ], [ 2, [ 21, 20, 6, 18 ] ] ]
    )

    assert_equal 25, Bot::Brain.new(view).card
  end

  test "takes a trick with the higher of two cards around the one on the table" do
    view = Bot::View.new(
      seat: 0, hand: [ 5, 7, 25 ].sum { |card| 1 << card }, bid: 6, declarer: 2, leader: 3, trick: [ 6 ],
      tricks: [ [ 2, [ 15, 14, 2, 13 ] ], [ 2, [ 12, 11, 3, 10 ] ], [ 2, [ 9, 8, 4, 16 ] ], [ 2, [ 23, 22, 17, 1 ] ], [ 2, [ 21, 20, 18, 0 ] ] ]
    )

    assert_equal 7, Bot::Brain.new(view).card
  end

  test "simulated deals score like the real game" do
    game = games(:playing_game)
    game.update!(insult_penalty: true)
    game.deal_cards!
    seats = game.ordered_players
    game.bids.build(player: seats[1], amount: 6).save!(validate: false)
    game.round_scores.destroy_all
    random = Random.new(4)

    31.times do
      player = game.active_player
      game.play_card!(player.playable_cards.order(:id).to_a.sample(random:))
      view = Bot::View.of(game, game.active_player)
      deal = view.deal([ 0 ] * 4)
      assert_equal seats.first(2).map { |seat| game.team_round_points(seat.team) }, deal.points
      assert_equal seats.index(game.active_player), deal.seat
    end
  end

  test "guesses give the strong hand to the one who bid high and named trump" do
    view = Bot::View.new(seat: 0, hand: 0x00FF0000, bids: [ nil, 9, nil, nil ], bid: 9, declarer: 2, dealer: 0, leader: 2, trick: [ 31 ])
    reds = ->(worlds) { worlds.sum { |hands| (hands[2] & Bot::Deal::SUIT_MASKS[3]).digits(2).sum } / 300.0 }

    informed = reds.(Bot::Belief.new(view).worlds(300, Random.new(1)))
    assert_operator informed, :>, reds.(Array.new(300) { |seed| view.guess(Random.new(seed)) }) + 0.5
  end

  test "believes a pass less from a strong hand, and a forced bid says nothing" do
    strong = [ 24, 27, 29, 30, 31, 23, 22, 7 ].sum { |card| 1 << card }
    weak = [ 1, 2, 9, 10, 17, 18, 25, 3 ].sum { |card| 1 << card }
    hands = ->(hand) { [ 0, hand, 0, 0 ] }
    belief = ->(bids, dealer) { Bot::Belief.new(Bot::View.new(seat: 0, hand: 0, bids:, dealer:, dealer_must_bid: true)) }

    passed = belief.([ nil ], 0)
    assert_operator passed.likelihood(hands.(weak)), :>, 3 * passed.likelihood(hands.(strong))
    forced = belief.([ nil, nil, nil, 6 ], 1)
    assert_in_delta forced.likelihood([ 0, weak, 0, 0 ]), forced.likelihood([ 0, strong, 0, 0 ])
  end

  test "four reds with the Joffre are worth a bid" do
    hand = [ 24, 27, 30, 31, 5, 6, 12, 18 ].sum { |card| 1 << card }

    assert bids(hand, :steady).count(&:itself) >= 9
  end

  test "styles bid differently with the same cards" do
    hand = [ 8, 10, 13, 19, 24, 25, 26, 29 ].sum { |card| 1 << card }
    taken = ->(style) { bids(hand, style).count(&:itself) }

    assert_operator taken.(:gambler), :>, taken.(:sitter)
  end

  test "takes brown by leading the Kaiser, which someone else must pick up" do
    view = Bot::View.new(seat: 0, hand: [ 16, 17, 23, 22, 7, 14, 1, 9 ].sum { |card| 1 << card }, bids: [ nil, nil, nil, 7 ], bid: 7, declarer: 0, dealer: 0, leader: 0)

    assert_equal Bot::Deal::KAISER, Bot::Brain.new(view, random: Random.new(1)).card
  end

  test "a simulated player saves a Kaiser trick with the Joffre, but never hands it to the other side" do
    trick = ->(cards, hand) do
      deal = Bot::Deal.new(hands: [ 0, 0, 0, hand.sum { |card| 1 << card } ], leader: 0, trump: 0, trick: cards)
      Bot::Instinct.choose(deal)
    end

    assert_equal Bot::Deal::JOFFRE, trick.([ 26, 31, 16 ], [ 24, 30 ])
    assert_equal 31, trick.([ 26, 25, 16 ], [ 24, 31 ])
    assert_equal 25, trick.([ 27, 26, 16 ], [ 24, 25, 31 ])
  end

  test "a team far ahead is better off, and winning the game is best" do
    view = Bot::View.new(seat: 0, hand: 0, scores: [ 20, 30 ], max_score: 41)

    assert_operator view.standing(5, 3, 0), :>, view.standing(3, 5, 0)
    assert_equal [ 1, 0 ], [ view.chance_to_win(21, 5, 0), view.chance_to_win(5, 11, 0) ]
    assert_operator view.standing(22, 4, 0), :>, view.standing(21, 5, 0)
    assert_in_delta Bot::View::GAME / 2, Bot::View.new(seat: 0, hand: 0).standing(4, 4, 0)
  end

  test "a weak hand is passed when a redeal is possible" do
    view = Bot::View.new(seat: 0, hand: [ 1, 2, 9, 10, 17, 18, 25, 26 ].sum { |card| 1 << card }, bids: [ nil, nil, nil ], dealer: 0)

    assert_nil Bot::Brain.new(view, random: Random.new(1)).bid
  end

  test "the doubter still bids an excellent hand" do
    assert bids([ 24, 27, 28, 29, 30, 31, 23, 15 ].sum { |card| 1 << card }, :doubter).any?
  end

  test "keeps the Joffre from opponents even when the game is already won" do
    view = Bot::View.new(
      seat: 0, hand: [ 24, 25, 1 ].sum { |card| 1 << card }, bid: 6, declarer: 2, leader: 1, trick: [ 31, 26, 27 ], scores: [ 40, 0 ],
      tricks: [ [ 2, [ 15, 14, 2, 13 ] ], [ 2, [ 12, 11, 3, 10 ] ], [ 2, [ 9, 8, 4, 16 ] ], [ 2, [ 23, 22, 5, 17 ] ], [ 2, [ 21, 20, 6, 18 ] ] ]
    )

    assert_equal [ 25 ], Array.new(10) { |seed| Bot::Brain.new(view, random: Random.new(seed)).card }.uniq
  end

  test "nobody's style makes them outbid their partner" do
    view = Bot::View.new(seat: 3, hand: [ 1, 2, 9, 10, 17, 18, 25, 26 ].sum { |card| 1 << card }, bids: [ 7, nil ], bid: 7, declarer: 1, dealer: 0)
    pushy = Bot::Style[:gambler].with(nerve: 50..50)

    assert_nil Bot::Brain.new(view, style: pushy, random: Random.new(1)).bid
  end

  test "throws the lowest card on a trick it can only lose" do
    view = Bot::View.new(
      seat: 0, hand: [ 1, 4, 5, 25 ].sum { |card| 1 << card }, bid: 6, declarer: 1, leader: 1, trick: [ 7, 0, 2 ],
      tricks: [ [ 1, [ 15, 14, 3, 13 ] ], [ 1, [ 12, 11, 24, 10 ] ], [ 1, [ 9, 8, 26, 16 ] ], [ 1, [ 23, 22, 27, 17 ] ] ]
    )

    assert_equal [ 1 ], Array.new(10) { |seed| Bot::Brain.new(view, random: Random.new(seed)).card }.uniq
  end

  test "the learned bots play whole hands by the rules" do
    %i[ simple loner veteran expert ].each do |level|
      seats = [ BotLab::Seat.new(level: Bot::Level[level].with(worlds: [ Bot::Level[level].worlds, 5 ].min), style: Bot::Style[:steady]) ] * 4
      hand = BotLab.play(seats, BotLab.shuffled(Random.new(3)), 2, Random.new(3))

      assert_equal 10, hand.points.sum
      assert_includes 6..12, hand.contract
    end
  end

  test "blue and green are worth the same to a learned bot" do
    cards = [ 1, 5, 7, 12, 14, 18, 24, 30 ]
    swap = ->(card) { card < 16 ? card ^ 8 : card }
    values = ->(hand) do
      rules = { seat: 0, hand: hand.sum { |card| 1 << card }, dealer: 0, dealer_must_bid: true }
      bidding = Bot::Experience.new(Bot::View.new(bids: [ nil, 6, nil ], bid: 6, declarer: 2, **rules))
      playing = Bot::Experience.new(Bot::View.new(bids: [ nil, nil, nil, 7 ], bid: 7, declarer: 0, leader: 0, **rules))
      [ *bidding.bid_values([ nil, 7, 8 ]).values, playing.card_values([ hand.first ])[hand.first] ]
    end

    values.(cards).zip(values.(cards.map(&swap))) { |one, other| assert_in_delta one, other, 0.0001 }
  end

  test "a learned bot falls back on imagining hands under rules it never learned" do
    usual = { seat: 0, hand: 0, dealer: 0, dealer_must_bid: true }
    level = ->(**rules) { Bot::Brain.new(Bot::View.new(**usual, **rules), level: Bot::Level[:expert]).level }

    assert_equal 1, level.().trust
    assert_equal [ 0, 200, 200 ], level.(minimum: 7).then { |other| [ other.trust, other.worlds, other.bid_worlds ] }
    assert_equal [ 0, 0 ], [ level.(insult: 5).trust, level.(bidder_wins: true).trust ]
  end

  test "a learned bot treats a very long game like the longest it practised" do
    hand = [ 1, 5, 7, 12, 14, 18, 24, 30 ].sum { |card| 1 << card }
    values = ->(max_score) { Bot::Experience.new(Bot::View.new(seat: 1, hand:, dealer: 0, dealer_must_bid: true, max_score:)).bid_values([ nil, 6, 7 ]) }

    assert_equal values.(65), values.(100)
  end

  test "every bot has a style and every style works" do
    assert_equal Bot::NAMES, Bot::STYLES.keys
    Bot::STYLES.each_value { |style| assert_equal style, Bot::Style[style].name }
  end

  test "each bot thinks at its own level unless one is set for all" do
    @game.seat_bots!(3)
    bots = @game.players.select { |player| player.user.bot? }
    assert_equal [ :easy ], bots.map { |bot| Bot.level_of(bot).name }.uniq

    [ nil, Rails.configuration.x.never_set ].each do |unset|
      Rails.configuration.x.bot_level = unset
      bots.each { |bot| assert_equal Bot::Style[Bot.style_of(bot)].level, Bot.level_of(bot).name }
    end
    assert_equal 4, Bot::STYLES.values.map { |style| Bot::Style[style].level }.uniq.size
  ensure
    Rails.configuration.x.bot_level = :easy
  end

  test "the four bots bid the same good hand differently" do
    hand = [ 7, 9, 13, 22, 24, 25, 26, 30 ]
    after_a_six = { seat: 3, bids: [ nil, 6 ], bid: 6, declarer: 2 }

    assert_equal [ 7 ], own_bids(hand, :steady, **after_a_six).uniq
    assert_equal [ 7 ], own_bids(hand, :doubter, **after_a_six).uniq
    assert_equal [ 7, 8 ], own_bids(hand, :gambler, **after_a_six).uniq.sort
    assert_equal [ nil ], own_bids(hand, :sitter, **after_a_six).uniq
  end

  test "a simple bot bids at least the minimum when it must and never jumps far" do
    weak = [ 0, 1, 2, 8, 9, 17, 18, 25 ]
    assert_equal [ 6 ], own_bids(weak, :sitter, dealer: 1, bids: [ nil, nil, nil ]).uniq

    strong = [ 24, 25, 26, 27, 28, 29, 30, 31 ]
    assert_equal [ 7 ], own_bids(strong, :sitter).uniq
  end

  test "bots cannot be found as friends" do
    @game.seat_bots!(1)
    bot = User.bots.first

    assert_empty User.by_email_or_code(bot.user_code)
    assert_empty User.by_email_or_code(bot.email_address)
  end

  test "a table never gets the same bot twice and bots are reused between games" do
    @game.seat_bots!(4)

    assert_equal 4, @game.users.distinct.count
    other = Game.create!(name: "Other", players: [ Player.new(user: users(:two), owner: true, dealer: true) ])
    other.seat_bots!(3)
    assert_operator User.bots.count, :<=, Bot::NAMES.size
  end

  test "a bot that leads again is asked to play again" do
    @game.seat_bots!(3)
    @game.update!(status: :bidding)
    bot = @game.current_bidder

    assert_enqueued_with(job: BotTurnJob, args: [ @game ]) { @game.start_turn!(just_played: bot) }
  end

  test "bots left waiting are nudged" do
    @game.seat_bots!(3)
    @game.update!(status: :bidding)
    clear_enqueued_jobs

    assert_enqueued_with(job: BotTurnJob, args: [ @game ]) { NudgeBotsJob.perform_now }
  end

  test "only people vote to end a game" do
    @game.seat_bots!(3)
    @game.update!(status: :bidding)

    @game.vote_to_end!(users(:one))

    assert_predicate @game, :ended?
  end

  test "one missing person cannot keep a game with bots going" do
    @game.players.create!(user: users(:two))
    @game.seat_bots!(2)
    @game.update!(status: :bidding)

    @game.vote_to_end!(users(:two))

    assert_predicate @game, :ended?
  end

  test "the game goes to the most recently active person when the owner leaves" do
    @game.players.create!(user: users(:two))
    @game.players.create!(user: users(:stranger_one))
    @game.seat_bots!(1)
    @game.update!(status: :bidding)
    users(:two).update!(last_active_at: 10.days.ago)
    users(:stranger_one).update!(last_active_at: 1.hour.ago)

    @game.replace_player!(@game.players.owner.sole, Bot.free_for(@game))

    assert_equal users(:stranger_one), @game.reload.owner
  end

  private

  def bids(hand, style)
    view = Bot::View.new(seat: 1, hand:, bids: [], dealer: 0, dealer_must_bid: true)
    Array.new(10) { |seed| Bot::Brain.new(view, level: Bot::Level[:expert], style: Bot::Style[style], random: Random.new(seed)).bid }
  end

  def own_bids(cards, style, **situation)
    style = Bot::Style[style]
    view = Bot::View.new(**{ seat: 1, dealer: 0, dealer_must_bid: true }.merge(situation), hand: cards.sum { |card| 1 << card })
    Array.new(20) { |seed| Bot::Brain.new(view, level: Bot::Level[style.level], style:, random: Random.new(seed)).bid }
  end

  def act(game, player)
    if game.bidding?
      must = game.dealer_must_bid? && player.dealer? && game.highest_bid.nil?
      game.place_bid!(player:, amount: must ? game.minimum_bid : nil)
    else
      game.play_card!(player.playable_cards.order(:rank).last)
    end
  end
end
