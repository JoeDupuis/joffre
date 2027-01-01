class Bot::Brain
  Deal = Bot::Deal
  Instinct = Bot::Instinct
  THRIFT = 0.5
  TRUMP_PRICE = 3
  PICTURES = 100
  LIKELY = 0.5
  BIG_BID = 10
  FAIR_CHANCE = 0.25
  SOLVED_FROM = 1
  SAME = 0.01
  SOLVABLE = { 7 => 30, 6 => 100 }.freeze

  attr_reader :level

  def initialize(view, level: Bot::Level[:strong], style: Bot::Style[:steady], random: Random.new)
    @view = view
    @level = Bot::Experience.covers?(view) ? level : level.without_experience
    @style = style
    @random = random
  end

  def card
    return solved_choice if solves?

    choice = first_choice
    return choice if (table(@view.hand).legal & ~Bot::View::ZEROS).zero?

    refused = []
    while special?(choice) && !well_placed?(choice)
      refused << choice
      choice = next_choice(refused)
    end
    choice
  end

  def card_values
    choices = distinct(@view.deal(@view.guess(@random)).legal)
    return { choices.first => 0.0 } if choices.one?

    known = @level.trust.zero? ? {} : Bot::Experience.new(@view).card_values(choices)
    imagined = @level.imagines? ? imagine(choices) : {}
    choices.to_h { |card| [ card, imagined.fetch(card, 0) + (known.fetch(card, 0) * @level.trust) + (@view.trump ? 0 : @style.lead_taste * (card & 7)) ] }
  end

  def solved_values
    choices = distinct(table(@view.hand).legal)
    totals = Hash.new(0.0)
    left = left_to_take
    count = [ @level.solves, SOLVABLE.fetch(@view.hand.digits(2).sum, @level.solves) ].min
    worlds(count).each do |hands|
      points = Bot::Solver.values(trump: @view.trump, leader: @view.leader, trick: @view.trick, hands:)
      choices.each do |card|
        odd = points.fetch(card)
        ours = @view.team == 1 ? odd : left - odd
        totals[card] += worth_of(@view.points[@view.team] + ours, @view.points[1 - @view.team] + left - ours, @view.bid, @view.declarer)
      end
    end
    totals.transform_values { |total| total / count }
  end

  def bid
    options = @view.bid_options(@style.raises)
    return options.first if options.size == 1

    return count_cards(options) if @level.bids == :counting

    return Game::MAXIMUM_BID if goes_for_everything?(options)

    values = bid_values(options)
    favourite = best_bid(values)
    nerve = partner_holds_the_bid? ? 0 : @style.nerve_today(@random)
    jump = favourite ? @style.jump * @random.rand * 2 : 0
    hopes = values.to_h { |amount, value| [ amount, amount ? value + nerve + (jump * (amount - options.compact.first)) : value ] }
    return best_bid(hopes) if best_bid(hopes).to_i < BIG_BID

    best_bid(hopes.to_h { |amount, hope| [ amount, long_shot?(amount) ? [ values[amount], hope ].min : hope ] })
  end

  def bid_values(options = @view.bid_options(@style.raises))
    @level.bids == :experience ? Bot::Experience.new(@view).bid_values(options) : imagine_bids(options)
  end

  private

  def solves?
    @level.solves.positive? && @view.tricks.size >= SOLVED_FROM && @view.insult.zero? && Bot::Solver.available?
  end

  def solved_choice
    values = solved_values
    best = values.values.max
    values.select { |_, value| value >= best - SAME }.keys.min_by { |card| [ special?(card) ? 2 : card >> 3 == @view.trump ? 1 : 0, card & 7 ] }
  end

  def left_to_take
    finished = @view.gone & ~@view.on_table
    @view.hand.digits(2).sum + [ Deal::JOFFRE, Deal::KAISER ].sum { |card| finished[card].zero? ? Deal::WORTH[card] : 0 }
  end

  def first_choice
    return @level.imagines.choose(table(@view.hand)) if @level.simple?

    slips? && values.many? ? second_best(values) : favourite(values)
  end

  def next_choice(refused)
    return @level.imagines.choose(table(@view.hand), except: refused.sum { |card| 1 << card }) if @level.simple?

    favourite(values.except(*refused))
  end

  def values
    @values ||= card_values
  end

  def favourite(values)
    values.max_by { |card, value| value - cost(card) }.first
  end

  def table(hand)
    hands = [ 0 ] * 4
    hands[@view.seat] = hand
    @view.deal(hands)
  end

  def well_placed?(zero)
    return takes_back_the_joffre?(zero) || chance_to_take(zero) <= 1 - LIKELY if zero == Deal::KAISER
    return unbeatable?(zero) if @view.trick.empty?

    chance_to_take(zero) >= LIKELY
  end

  def takes_back_the_joffre?(card)
    deal = table(@view.hand)
    @view.trick.include?(Deal::JOFFRE) && deal.beats?(card) && (deal.best_seat ^ @view.seat).odd?
  end

  def unbeatable?(card)
    return false if @view.trump.nil?

    (@view.unseen & (Deal::SUIT_MASKS[card >> 3] | Deal::SUIT_MASKS[@view.trump])).zero?
  end

  def chance_to_take(card)
    taken = worlds(PICTURES).count do |hands|
      deal = @view.deal(hands.dup).play(card)
      (3 - @view.trick.size).times { deal.play(@level.imagines.choose(deal)) }
      (deal.leader ^ @view.seat).even?
    end
    taken.fdiv(PICTURES)
  end

  def slips?
    @style.slips.positive? && @random.rand < @style.slips
  end

  def second_best(values)
    values.sort_by { |_, value| -value }.second.first
  end

  def best_bid(values)
    values.max_by { |amount, value| [ value, -amount.to_i ] }.first
  end

  def count_cards(options)
    lowest = options.compact.first
    promise = Instinct.best_promise(@view.hand) + @style.nerve_today(@random) - (partner_holds_the_bid? ? 1 : 0)
    return options.first if promise < lowest

    [ lowest + 1, promise.floor, Game::MAXIMUM_BID ].min
  end

  def imagine(choices)
    totals = Hash.new(0.0)
    worlds(@level.worlds).each do |hands|
      deal = @view.deal(hands)
      choices.each { |card| totals[card] += worth(@level.imagines.finish(deal.dup.play(card)), @view.bid) }
    end
    totals.transform_values { |total| total / @level.worlds }
  end

  def cost(card)
    return 0 if @view.trump.nil?

    trumped = card >> 3 == @view.trump && @view.trick.any?
    THRIFT * ((card & 7) + (trumped ? TRUMP_PRICE : 0)) / 7
  end

  def imagine_bids(options)
    totals = Hash.new(0.0)
    lead = Instinct.opening(@view.hand)
    worlds(@level.bid_worlds).each do |hands|
      outcomes = {}
      options.each do |amount|
        declarer, final = auction(hands, amount)
        if declarer.nil?
          totals[amount] += @view.standing(0, 0, @view.team)
          next
        end

        outcomes[declarer] ||= begin
          deal = Deal.new(hands: hands.dup, leader: declarer, insult: @view.insult)
          deal.play(lead) if declarer == @view.seat
          @level.imagines.finish(deal)
        end
        totals[amount] += worth(outcomes[declarer], final, declarer)
      end
    end
    options.to_h { |amount| [ amount, totals[amount] / @level.bid_worlds ] }
  end

  def goes_for_everything?(options)
    @style.all_or_nothing && !partner_holds_the_bid? && options.include?(Game::MAXIMUM_BID) && !long_shot?(Game::MAXIMUM_BID)
  end

  def imagined_points
    lead = Instinct.opening(@view.hand)
    @imagined_points ||= worlds(PICTURES).map do |hands|
      deal = Deal.new(hands: hands.dup, leader: @view.seat, insult: @view.insult)
      @level.imagines.finish(deal.play(lead)).points[@view.team]
    end
  end

  def long_shot?(amount)
    amount.to_i >= BIG_BID && imagined_points.count { |points| points >= amount } < FAIR_CHANCE * PICTURES
  end

  def partner_holds_the_bid?
    @view.declarer && @view.declarer & 1 == @view.team
  end

  def worlds(count)
    return Array.new(count) { @view.guess(@random) } unless @level.reads_bids

    Bot::Belief.new(@view).worlds(count, @random)
  end

  def auction(hands, amount)
    declarer = @view.declarer
    high = @view.bid
    declarer, high = @view.seat, amount if amount

    @view.bidders_after.each do |seat|
      minimum = @view.minimum_after(high, seat)
      wish = Instinct.bid(hands[seat], minimum)
      wish ||= minimum if high.nil? && @view.must_bid?(seat)
      declarer, high = seat, wish if wish
    end
    [ declarer, high ]
  end

  def worth(deal, bid, declarer = @view.declarer)
    worth_of(deal.points[@view.team], deal.points[1 - @view.team], bid, declarer)
  end

  def worth_of(ours, theirs, bid, declarer)
    if (declarer & 1) == @view.team
      ours = -bid if ours < bid
    elsif theirs < bid
      theirs = -bid
    end
    @view.standing(ours, theirs, declarer & 1)
  end

  def distinct(legal)
    hidden = @view.unseen | @view.on_table
    cards = []
    (0...32).each do |card|
      next if legal[card].zero?

      previous = cards.last
      same = previous && previous >> 3 == card >> 3 && !special?(previous) && ((hidden >> previous) & ((1 << (card - previous)) - 1)).zero?
      cards << card unless same
    end
    cards
  end

  def special?(card)
    Deal::WORTH[card] != 0
  end
end
