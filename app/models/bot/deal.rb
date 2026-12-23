class Bot::Deal
  SUITS = 4
  RANKS = 8
  SUIT_MASKS = Array.new(SUITS) { |suit| 0xFF << (suit * RANKS) }.freeze
  FULL_DECK = 0xFFFFFFFF
  JOFFRE = 24
  KAISER = 16
  WORTH = Array.new(SUITS * RANKS, 0).tap { |worth| worth[JOFFRE] = 5; worth[KAISER] = -3 }.freeze

  attr_reader :hands, :trump, :leader, :trick, :points, :gone, :best_seat, :pot, :declarer

  def initialize(hands:, leader:, declarer: leader, trump: nil, trick: [], points: [ 0, 0 ], gone: 0, insult: 0)
    @hands = hands
    @leader = leader
    @declarer = declarer
    @trump = trump
    @points = points
    @gone = gone
    @insult = insult
    clear_trick
    trick.each { |card| lay(card) }
  end

  def initialize_copy(other)
    @hands = other.hands.dup
    @points = other.points.dup
    @trick = other.trick.dup
  end

  def seat
    (@leader + @trick.size) & 3
  end

  def finished?
    @hands[seat].zero?
  end

  def led
    @trick.first&.>>(3)
  end

  def legal
    hand = @hands[seat]
    return hand if @trick.empty?

    following = hand & SUIT_MASKS[led]
    following.zero? ? hand : following
  end

  def play(card)
    @hands[seat] ^= 1 << card
    @trump ||= card >> 3
    lay(card)
    finish_trick if @trick.size == 4
    self
  end

  def strength(card)
    suit = card >> 3
    return 16 + (card & 7) if suit == @trump
    return 8 + (card & 7) if @trick.empty? || suit == led

    0
  end

  def beats?(card)
    strength(card) > @best_strength
  end

  private

  def lay(card)
    strength = strength(card)
    if strength > @best_strength
      @best_strength = strength
      @best_seat = seat
    end
    @pot += WORTH[card]
    @gone |= 1 << card
    @trick << card
  end

  def finish_trick
    @points[@best_seat & 1] += @pot
    charge_insult if @insult.positive?
    @leader = @best_seat
    clear_trick
  end

  def charge_insult
    joffre = @trick.index(JOFFRE)
    kaiser = @trick.index(KAISER)
    return unless joffre && kaiser && (@leader + kaiser) & 3 == @best_seat

    @points[(@leader + joffre) & 1] -= @insult
  end

  def clear_trick
    @trick = []
    @pot = 1
    @best_strength = -1
    @best_seat = nil
  end
end
