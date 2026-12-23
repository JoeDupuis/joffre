class Bot::Brain
  Deal = Bot::Deal
  Instinct = Bot::Instinct
  WIN = 25
  WORLDS = 200

  def initialize(view, worlds: WORLDS, random: Random.new)
    @view = view
    @worlds = worlds
    @random = random
  end

  def card
    choices = distinct(@view.deal(@view.guess(@random)).legal)
    return choices.first if choices.one?

    totals = Hash.new(0)
    @worlds.times do
      deal = @view.deal(@view.guess(@random))
      choices.each { |card| totals[card] += worth(Instinct.finish(deal.dup.play(card)), @view.bid) }
    end
    choices.max_by { |card| totals[card] }
  end

  def bid
    options = @view.bid_options
    return options.first if options.one?

    totals = Hash.new(0)
    lead = Instinct.opening(@view.hand)
    @worlds.times do
      hands = @view.guess(@random)
      outcomes = {}
      options.each do |amount|
        declarer, final = auction(hands, amount)
        next if declarer.nil?

        outcomes[declarer] ||= begin
          deal = Deal.new(hands: hands.dup, leader: declarer, insult: @view.insult)
          deal.play(lead) if declarer == @view.seat
          Instinct.finish(deal)
        end
        totals[amount] += worth(outcomes[declarer], final, declarer)
      end
    end
    options.max_by { |amount| [ totals[amount], -amount.to_i ] }
  end

  private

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
    ours - theirs + (WIN * @view.game_won(ours, theirs, declarer & 1))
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
