module Bot::Instinct
  Deal = Bot::Deal
  BASE = 1.27
  SPECIAL = 1 << Deal::JOFFRE | 1 << Deal::KAISER

  module_function

  def finish(deal)
    deal.play(choose(deal)) until deal.finished?
    deal
  end

  def choose(deal)
    legal = deal.legal
    return top(legal) if (legal & (legal - 1)).zero?
    return opening(legal) if deal.trump.nil?

    deal.trick.empty? ? lead(deal, legal) : follow(deal, legal)
  end

  def opening(hand)
    top(hand & Deal::SUIT_MASKS[best_trump(hand)])
  end

  def bid(hand, minimum)
    promise = promise(hand, best_trump(hand))
    [ minimum, promise.floor ].max.clamp(..Game::MAXIMUM_BID) if minimum <= Game::MAXIMUM_BID && promise >= minimum
  end

  def best_trump(hand)
    (0...Deal::SUITS).select { |suit| (hand & Deal::SUIT_MASKS[suit]).nonzero? }.max_by { |suit| promise(hand, suit) }
  end

  def promise(hand, trump)
    BASE + (hand[Deal::JOFFRE] * 0.24) + (hand[Deal::KAISER] * 0.56) +
      (0...Deal::SUITS).sum { |suit| (suit == trump ? TRUMP : SIDE)[(hand >> (suit * 8)) & 0xFF] }
  end

  def best_promise(hand)
    promise = BASE + (hand[Deal::JOFFRE] * 0.24) + (hand[Deal::KAISER] * 0.56)
    edge = -Float::INFINITY
    0.step(24, 8) do |shift|
      cards = (hand >> shift) & 0xFF
      promise += SIDE[cards]
      edge = EDGE[cards] if cards.positive? && EDGE[cards] > edge
    end
    promise + edge
  end

  def lead(deal, hand)
    unseen = Deal::FULL_DECK & ~(deal.gone | hand)
    trumps = Deal::SUIT_MASKS[deal.trump]

    if (unseen & trumps).nonzero? && (deal.declarer ^ deal.seat) & 1 == 0 && (hand & trumps).nonzero?
      card = top(hand & trumps)
      return card if master?(card, unseen)
    end

    (0...Deal::SUITS).each do |suit|
      next if suit == deal.trump

      cards = hand & Deal::SUIT_MASKS[suit]
      next if cards.zero?

      card = top(cards)
      return card if card & 7 != 0 && master?(card, unseen)
    end

    plain = hand & ~SPECIAL
    return bottom(hand) if plain.zero?

    side = plain & ~trumps
    bottom_rank(side.zero? ? plain : side)
  end

  def follow(deal, legal)
    seat = deal.seat
    last = deal.trick.size == 3
    unseen = Deal::FULL_DECK & ~(deal.gone | deal.hands[seat])

    if (deal.best_seat ^ seat) & 1 == 0
      best = deal.trick[(deal.best_seat - deal.leader) & 3]
      return Deal::JOFFRE if legal[Deal::JOFFRE] == 1 && (last || master?(best, unseen))
      return discard(deal, legal) if last || master?(best, unseen)
    end

    return duck(deal, legal) if deal.pot.negative?

    winners = winning(deal, legal)
    return give_up(deal, legal) if winners.zero?

    if last
      return Deal::JOFFRE if winners[Deal::JOFFRE] == 1
      return bottom_strength(deal, winners & ~(1 << Deal::KAISER)) if (winners & ~(1 << Deal::KAISER)).nonzero?

      return give_up(deal, legal)
    end

    in_led = winners & Deal::SUIT_MASKS[deal.led]
    return bottom_strength(deal, winners) if in_led.zero?

    card = top(in_led)
    return card if master?(card, unseen) || deal.pot > 1

    (deal.best_seat ^ seat) & 1 == 0 ? discard(deal, legal) : card
  end

  def duck(deal, legal)
    winners = winning(deal, legal)
    return Deal::JOFFRE if deal.trick.size == 3 && winners[Deal::JOFFRE] == 1

    plain = legal & ~(1 << Deal::JOFFRE)
    losers = plain & ~winners
    losers.zero? ? bottom_strength(deal, plain) : discard(deal, losers)
  end

  def give_up(deal, legal)
    return Deal::KAISER if legal[Deal::KAISER] == 1

    discard(deal, legal)
  end

  def discard(deal, legal)
    plain = legal & ~SPECIAL
    return legal[Deal::KAISER] == 1 && (deal.best_seat ^ deal.seat) & 1 == 1 ? Deal::KAISER : top(legal) if plain.zero?

    side = plain & ~Deal::SUIT_MASKS[deal.trump]
    bottom_rank(side.zero? ? plain : side)
  end

  def winning(deal, legal)
    cards = 0
    while legal.nonzero?
      card = bottom(legal)
      cards |= 1 << card if deal.beats?(card)
      legal &= legal - 1
    end
    cards
  end

  def bottom_strength(deal, mask)
    trumps = mask & Deal::SUIT_MASKS[deal.trump]
    side = mask & ~trumps
    bottom(side.zero? ? trumps : side)
  end

  def master?(card, unseen)
    (unseen & Deal::SUIT_MASKS[card >> 3]) >> card == 0
  end

  def top(mask)
    mask.bit_length - 1
  end

  def bottom(mask)
    (mask & -mask).bit_length - 1
  end

  def bottom_rank(mask)
    (0...8).each do |rank|
      column = mask & (0x01010101 << rank)
      return bottom(column) if column.nonzero?
    end
  end

  TRUMP_RANKS = [ 0.74, 0.7, 0.78, 0.79, 0.91, 1.11, 1.35, 1.66 ].freeze
  SIDE_RANKS = [ 0, 0, 0, 0, 0, 0.11, 0.29, 0.75 ].freeze
  TRUMP = Array.new(256) { |cards| (0..7).sum { |rank| cards[rank] * TRUMP_RANKS[rank] } }.freeze
  SIDE = Array.new(256) do |cards|
    shortness = { 0 => 0.91, 1 => 0.32 }.fetch(cards.digits(2).sum, 0)
    (0..7).sum { |rank| cards[rank] * SIDE_RANKS[rank] } + (cards[7] * cards[6] * 0.35) + shortness
  end.freeze
  EDGE = TRUMP.zip(SIDE).map { |trump, side| trump - side }.freeze
end
