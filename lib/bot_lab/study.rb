class BotLab::Study
  Belief = Bot::Belief
  Bid = Data.define(:user_id, :hand, :amount, :minimum)
  SPREADS = (0.3..2.5).step(0.1).map { |spread| spread.round(1) }.freeze
  LEANS = (-2.0..2.0).step(0.25).to_a.freeze
  FEWEST = 100

  def initialize(hands: PlayedHand.where(status: %i[ played passed ]), sample: 500, random: Random.new)
    @hands = hands.includes(:moves).order(id: :desc).to_a
    @sample = sample
    @random = random
  end

  def report
    [ "#{@hands.size} hands, #{bids.size} bids and #{cards.size} cards played by people", bidding, trumps, *players ].join("\n")
  end

  def bids
    @bids ||= @hands.flat_map { |hand| bids_in(hand) }
  end

  def cards
    @cards ||= @hands.flat_map { |hand| hand.moves.select { |move| move.card? && move.person? }.map { |move| [ hand, move ] } }
  end

  def best_bidding_fit
    LEANS.product(SPREADS).min_by { |lean, spread| bid_surprise(lean, spread) }
  end

  def view_at(hand, move, **changes)
    before = hand.moves.select { |other| other.number < move.number }
    played = before.select(&:card?)
    tricks = played.each_slice(4).map { |trick| [ trick.first.seat, trick.map(&:value) ] }
    trick = tricks.any? && tricks.last.last.size < 4 ? tricks.pop.last : []

    Bot::View.new(
      seat: move.seat, hand: mask(hand.deal[move.seat] - played.map(&:value)),
      bid: hand.contract, declarer: hand.declarer, bids: before.select(&:bid?).map(&:value),
      tricks:, trick:, leader: (move.seat - trick.size) & 3,
      scores: hand.scores, dealer: hand.dealer, **rules_of(hand), **changes
    )
  end

  private

  def bids_in(hand)
    high = nil
    rules = rules_of(hand)
    hand.moves.select(&:bid?).filter_map do |move|
      dealer = move.seat == hand.dealer
      minimum = high.nil? ? rules[:minimum] : high + (rules[:dealer_can_match] && dealer ? 0 : 1)
      forced = high.nil? && dealer && rules[:dealer_must_bid]
      high = move.value || high
      Bid.new(user_id: move.user_id, hand: mask(hand.deal[move.seat]), amount: move.value, minimum:) if move.person? && !forced && minimum <= Game::MAXIMUM_BID
    end
  end

  def rules_of(hand)
    rules = hand.rules
    {
      minimum: rules["minimum_bid"],
      max_score: rules["max_score"],
      insult: rules["insult_penalty"] ? Game::INSULT : 0,
      dealer_must_bid: rules["all_players_pass_strategy"] == "dealer_must_bid",
      dealer_can_match: rules["dealer_can_match"],
      bidder_wins: rules["bidder_wins_double_finish"]
    }
  end

  def mask(cards)
    cards.sum { |card| 1 << card }
  end

  def bid_surprise(lean, spread)
    belief = Belief.new(Bot::View.new(seat: 0, hand: 0), lean:, bid_spread: spread)
    bids.sum { |bid| -Math.log(belief.bid_chance(bid.hand, bid.amount, bid.minimum)) } / bids.size
  end

  def trump_surprise(openings, spread)
    openings.sum do |hand, trump|
      view = Bot::View.new(seat: 0, hand: 0, trick: [ trump << 3 ], leader: 1, declarer: 1)
      -Math.log(Belief.new(view, trump_spread: spread).trump_chance(hand))
    end / openings.size
  end

  def bidding
    return "Bidding: not enough to learn from yet (#{FEWEST} bids needed)" if bids.size < FEWEST

    lean, spread = best_bidding_fit
    format("Bidding: BID_LEAN %.2f and BID_SPREAD %.1f fit people best (surprise %.3f, today %.3f)",
      lean, spread, bid_surprise(lean, spread), bid_surprise(Belief::BID_LEAN, Belief::BID_SPREAD))
  end

  def trumps
    openings = cards.select { |hand, move| move.number == hand.moves.count(&:bid?) + 1 }.map { |hand, move| [ mask(hand.deal[move.seat]), move.value >> 3 ] }
    return "Trump: not enough to learn from yet (#{FEWEST} hands needed)" if openings.size < FEWEST

    spread = SPREADS.min_by { |candidate| trump_surprise(openings, candidate) }
    format("Trump: TRUMP_SPREAD %.1f fits people best (surprise %.3f, today %.3f)",
      spread, trump_surprise(openings, spread), trump_surprise(openings, Belief::TRUMP_SPREAD))
  end

  def players
    losses = cards.sample(@sample, random: @random).filter_map { |hand, move| [ move.user_id, points_lost(hand, move) ] }.group_by(&:first)
    chances = bids.group_by(&:user_id)
    (losses.keys | chances.keys).compact.sort.map do |user_id|
      lost = losses.fetch(user_id, []).filter_map(&:last)
      own = chances.fetch(user_id, [])
      format("Player %d: gives up %s points a card (%d looked at), bids %s of the time (%d chances)", user_id,
        lost.any? ? (lost.sum / lost.size).round(2) : "?", lost.size, own.any? ? "#{100 * own.count(&:amount) / own.size}%" : "?", own.size)
    end
  end

  def points_lost(hand, move)
    values = Bot::Brain.new(view_at(hand, move, max_score: Float::INFINITY), random: @random).card_values
    return if values.one?

    same = values.keys.select { |card| card >> 3 == move.value >> 3 && card <= move.value }.max
    values.values.max - values[same]
  end
end
