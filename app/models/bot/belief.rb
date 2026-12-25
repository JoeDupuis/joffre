class Bot::Belief
  Instinct = Bot::Instinct
  TRIES = 2
  SURPRISE = 0.03
  BID_LEAN = 0
  BID_SPREAD = 0.7
  TRUMP_SPREAD = 0.5

  def initialize(view, bid_spread: BID_SPREAD, trump_spread: TRUMP_SPREAD, lean: BID_LEAN)
    @view = view
    @bid_spread = bid_spread
    @trump_spread = trump_spread
    @lean = lean
    @clues = clues
  end

  def worlds(count, random)
    return Array.new(count) { @view.guess(random) } if @clues.empty? && trump_leader.nil?

    guesses = Array.new(count * TRIES) { @view.guess(random) }
    total = 0.0
    reach = guesses.map { |hands| total += likelihood(hands) }
    step = total / count
    mark = random.rand * step
    index = 0
    Array.new(count) do
      index += 1 while index < guesses.size - 1 && reach[index] < mark
      mark += step
      guesses[index]
    end
  end

  def likelihood(hands)
    chance = @clues.reduce(1.0) { |product, (seat, amount, minimum)| product * bid_chance(hands[seat] | @view.remembered[seat], amount, minimum) }
    chance *= trump_chance(hands[trump_leader] | @view.remembered[trump_leader]) if trump_leader
    chance
  end

  def bid_chance(hand, amount, minimum)
    promise = Instinct.best_promise(hand) + @lean
    margin = amount ? promise - amount : minimum - promise
    allow_surprise(1 / (1 + Math.exp(-margin / @bid_spread)))
  end

  def trump_chance(hand)
    picked = Instinct.promise(hand, @view.trump)
    others = (0...Bot::Deal::SUITS).sum do |suit|
      (hand & Bot::Deal::SUIT_MASKS[suit]).zero? ? 0 : Math.exp((Instinct.promise(hand, suit) - picked) / @trump_spread)
    end
    allow_surprise(1 / others)
  end

  private

  def allow_surprise(chance)
    SURPRISE + ((1 - SURPRISE) * chance)
  end

  def trump_leader
    @view.declarer if @view.trump && @view.declarer != @view.seat
  end

  def clues
    high = nil
    @view.bids.each_with_index.filter_map do |amount, index|
      seat = @view.bidder(index)
      minimum = @view.minimum_after(high, seat)
      forced = high.nil? && @view.must_bid?(seat)
      high = amount if amount
      [ seat, amount, minimum ] unless seat == @view.seat || minimum > Game::MAXIMUM_BID || (forced && amount == minimum)
    end
  end
end
