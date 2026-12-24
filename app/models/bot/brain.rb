class Bot::Brain
  Deal = Bot::Deal
  Instinct = Bot::Instinct

  def initialize(view, level: Bot::Level[:strong], style: Bot::Style[:steady], random: Random.new)
    @view = view
    @level = level
    @style = style
    @random = random
  end

  def card
    values = card_values
    values.one? ? values.keys.first : wander(values)
  end

  def card_values
    choices = distinct(@view.deal(@view.guess(@random)).legal)
    return { choices.first => 0.0 } if choices.one?

    totals = Hash.new(0.0)
    worlds(@level.worlds).each do |hands|
      deal = @view.deal(hands)
      choices.each { |card| totals[card] += worth(@level.imagines.finish(deal.dup.play(card)), @view.bid) }
    end
    totals.to_h { |card, total| [ card, (total / @level.worlds) + (@view.trump ? 0 : @style.lead_taste * (card & 7)) ] }
  end

  def bid
    options = @view.bid_options(@style.raises)
    return options.first if options.size == 1

    totals = Hash.new(0)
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
    nerve = partner_holds_the_bid? ? 0 : @style.nerve_today(@random) * @level.bid_worlds
    options.each { |amount| totals[amount] += nerve if amount }
    options.max_by { |amount| [ totals[amount], -amount.to_i ] }
  end

  private

  def partner_holds_the_bid?
    @view.declarer && @view.declarer & 1 == @view.team
  end

  def worlds(count)
    return Array.new(count) { @view.guess(@random) } unless @level.reads_bids

    Bot::Belief.new(@view).worlds(count, @random)
  end

  def wander(values)
    best = values.values.max
    chances = values.transform_values { |value| Math.exp((value - best) / @style.wander) }
    pick = @random.rand * chances.values.sum
    chances.find { |_, chance| (pick -= chance).negative? }&.first || values.key(best)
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
    ours = deal.points[@view.team]
    theirs = deal.points[1 - @view.team]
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
