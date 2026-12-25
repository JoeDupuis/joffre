module Bot::Habits
  Deal = Bot::Deal
  Instinct = Bot::Instinct
  FILE = Rails.root.join("config/bots/habits.json")
  LEADS = 9
  SITUATIONS = LEADS + 144
  CARDS = 48
  SUITS = 24
  COUNT = Array.new(256) { |cards| cards.digits(2).sum }.freeze
  LENGTH = COUNT.map { |count| [ count, 3 ].min }.freeze
  LEFT = COUNT.map { |count| count.zero? ? 0 : (count < 4 ? 1 : 2) }.freeze
  HIGHER = Array.new(8) { |rank| Array.new(256) { |cards| [ COUNT[cards >> (rank + 1)], 3 ].min }.freeze }.freeze

  LEARNED = JSON.parse(FILE.read).values_at("cards", "suits").flat_map(&:flatten).freeze

  module_function

  def finish(deal)
    deal.play(choose(deal)) until deal.finished?
    deal
  end

  def choose(deal, weights = LEARNED, except: 0)
    legal = deal.legal & ~except
    return Instinct.top(legal) if (legal & (legal - 1)).zero?
    return Instinct.opening(legal) if deal.trump.nil?

    unseen = unseen(deal)
    situation = situation(deal, unseen)
    best = nil
    best_weight = -Float::INFINITY
    while legal.nonzero?
      card = (legal & -legal).bit_length - 1
      legal &= legal - 1
      weight = weights[card_trait(deal, unseen, situation, card)] + weights[suit_trait(deal, unseen, situation, card)]
      next unless weight > best_weight

      best = card
      best_weight = weight
    end
    best
  end

  def unseen(deal)
    Deal::FULL_DECK & ~(deal.gone | deal.hands[deal.seat])
  end

  def situation(deal, unseen)
    seat = deal.seat
    hand = deal.hands[seat]
    trumps = Deal::SUIT_MASKS[deal.trump]
    bidders = (deal.declarer ^ seat) & 1 == 0
    if deal.trick.empty?
      role = bidders ? (deal.declarer == seat ? 1 : 2) : 0
      return (role * 3) + ((unseen & trumps).zero? ? 0 : (hand & trumps).zero? ? 1 : 2)
    end

    winning = deal.trick[(deal.best_seat - deal.leader) & 3]
    safety = if !Instinct.master?(winning, unseen) then 0
    elsif winning >> 3 != deal.trump && (unseen & trumps).nonzero? then 1
    else 2
    end
    partner = (deal.best_seat ^ seat) & 1 == 0 ? 1 : 0
    LEADS + (((((deal.trick.size - 1) * 3) + safety) * 2 + partner) * 8) + (bidders ? 4 : 0) +
      ((hand & Deal::SUIT_MASKS[deal.led]).zero? ? 2 : 0) + (deal.pot > 1 ? 1 : 0)
  end

  def card_trait(deal, unseen, situation, card)
    kind = if card == Deal::JOFFRE then 0
    elsif card == Deal::KAISER then 1
    elsif card >> 3 == deal.trump then 2
    else 3
    end
    higher = HIGHER[card & 7][(unseen >> (card & 24)) & 0xFF]
    edge = deal.trick.empty? ? card & 7 >= 5 : deal.beats?(card)
    (situation * CARDS) + (((kind * 4) + higher) * 3) + (edge ? 1 : 0)
  end

  def suit_trait(deal, unseen, situation, card)
    shift = card & 24
    trump = card != Deal::JOFFRE && card != Deal::KAISER && card >> 3 == deal.trump
    (SITUATIONS * CARDS) + (situation * SUITS) + (((trump ? 4 : 0) + LENGTH[(deal.hands[deal.seat] >> shift) & 0xFF]) * 3) + LEFT[(unseen >> shift) & 0xFF]
  end
end
