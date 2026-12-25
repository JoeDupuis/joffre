class Bot::Experience
  Deal = Bot::Deal
  FILE = Rails.root.join("config/bots/experience.bin")
  WIDE = 192
  NARROW = 48
  PLANES = 14
  TRUMPS = { 3 => 0, 2 => 1, 1 => 2, 0 => 2 }.freeze
  VOIDS = PLANES * 32 * 3
  WINNER = VOIDS + 36
  FINISHED = WINNER + 4
  TRICK = FINISHED + 1
  BIDS = TRICK + 8
  DEALER = BIDS + 32
  CONTRACT = DEALER + 4
  NEEDED = CONTRACT + 16
  SCORES = NEEDED + 48
  POINTS = SCORES + 28
  CARD_INPUTS = POINTS + 56
  BID_INPUTS = 132
  BID_OUTPUTS = 8
  SCALE = 10.0
  FARTHEST = 12

  Network = Data.define(:inputs, :wide_bias, :narrow, :narrow_bias, :outputs, :output_bias) do
    def values(situations)
      shared = situations.reduce(:&)
      base = add(wide_bias, shared)
      situations.map { |situation| read(add(base, situation - shared)) }
    end

    private

    def add(sums, situation)
      sums = sums.dup
      situation.each do |input|
        weights = inputs[input]
        index = 0
        while index < WIDE
          sums[index] += weights[index]
          index += 1
        end
      end
      sums
    end

    def read(sums)
      active = (0...WIDE).select { |index| sums[index].positive? }
      hidden = narrow.each_with_index.map do |weights, unit|
        total = narrow_bias[unit]
        active.each { |index| total += weights[index] * sums[index] }
        total.positive? ? total : 0.0
      end
      outputs.each_with_index.map { |weights, unit| weights.each_with_index.sum(output_bias[unit]) { |weight, index| weight * hidden[index] } }
    end
  end

  class << self
    def covers?(view)
      view.usual_rules?
    end

    def cards
      networks.first
    end

    def bids
      networks.last
    end

    def networks
      @networks ||= load(FILE.binread.unpack("e*"))
    end

    private

    def load(numbers)
      [ [ CARD_INPUTS, 1 ], [ BID_INPUTS, BID_OUTPUTS ] ].map do |inputs, outputs|
        Network.new(
          inputs: numbers.shift(inputs * WIDE).each_slice(WIDE).to_a, wide_bias: numbers.shift(WIDE),
          narrow: numbers.shift(NARROW * WIDE).each_slice(WIDE).to_a, narrow_bias: numbers.shift(NARROW),
          outputs: numbers.shift(outputs * NARROW).each_slice(NARROW).to_a, output_bias: numbers.shift(outputs)
        )
      end
    end
  end

  def initialize(view)
    @view = view
  end

  def card_values(cards)
    situations = cards.map { |card| after(card) }
    cards.zip(self.class.cards.values(situations).map { |value| value.first * SCALE }).to_h
  end

  def bid_values(options)
    values = self.class.bids.values([ before_bidding ]).first
    options.to_h { |amount| [ amount, values[amount ? amount - @view.minimum + 1 : 0] * SCALE ] }
  end

  private

  def after(card)
    seat = @view.seat
    trick = [ *@view.trick, card ]
    leader = @view.leader
    trump = @view.trump || card >> 3
    places = places(trump)
    kind = TRUMPS.fetch(trump)
    hand = @view.hand & ~(1 << card)
    points = @view.points
    winner = winner(trick, leader, trump)
    played = @view.remembered.dup
    played[seat] |= 1 << card
    led = @view.led.dup
    led[seat] |= 1 << card if trick.one?
    if trick.size == 4
      points = points.dup
      points[winner & 1] += trick.sum(1) { |laid| Deal::WORTH[laid] }
    end

    inputs = []
    plane = lambda do |cards, number|
      (0...32).each { |code| inputs << (((kind * PLANES) + number) * 32) + (places[code >> 3] * 8) + (code & 7) if cards[code] == 1 }
    end
    plane.(hand, 0)
    plane.(Deal::FULL_DECK & ~(played.reduce(:|) | hand), 1)
    4.times do |turn|
      other = (seat + turn) & 3
      position = (other - leader) & 3
      plane.(position < trick.size ? 1 << trick[position] : 0, 6 + turn)
      plane.(played[other], 2 + turn)
      plane.(led[other], 10 + turn)
    end
    voids = @view.voids
    1.upto(3) do |turn|
      4.times { |suit| inputs << VOIDS + (kind * 12) + ((turn - 1) * 4) + places[suit] if voids[(seat + turn) & 3][suit] }
    end

    declarer = @view.declarer
    side = (declarer ^ seat) & 1
    inputs << WINNER + ((winner - seat) & 3)
    inputs << FINISHED if trick.size == 4
    inputs << TRICK + (@view.played.sum { |cards| cards.digits(2).sum } / 4)
    4.times { |turn| inputs << BIDS + (turn * 8) + step(bid_of((seat + turn) & 3), 7) }
    inputs << DEALER + ((@view.dealer - seat) & 3)
    inputs << CONTRACT + (side * 8) + [ 7, @view.bid - @view.minimum ].min
    inputs << NEEDED + (side * 24) + (@view.bid - points[declarer & 1] + 10).clamp(0, 23)
    inputs << SCORES + distance(@view.team)
    inputs << SCORES + 14 + distance(1 - @view.team)
    inputs << POINTS + (((declarer - seat) & 3) * 14) + (points[@view.team] + 3).clamp(0, 13)
  end

  def before_bidding
    seat = @view.seat
    suits = Array.new(4) { |suit| (@view.hand >> (suit * 8)) & 0xFF }
    places = [ 0, 1, 2, 3 ]
    places[0], places[1] = 1, 0 if ([ suits[1].digits(2).sum, suits[1] ] <=> [ suits[0].digits(2).sum, suits[0] ]).positive?

    inputs = (0...32).filter_map { |card| (places[card >> 3] * 8) + (card & 7) if @view.hand[card] == 1 }
    @view.bids.each_with_index { |amount, index| inputs << 32 + ((((@view.bidder(index) - seat) & 3) - 1) * 9) + step(amount, 8) }
    inputs << 59 + step(@view.bid, 8)
    inputs << 68 + ((@view.declarer - seat) & 3) if @view.declarer
    inputs << 72 + ((@view.dealer - seat) & 3)
    inputs << 76 + distance(@view.team)
    inputs << 90 + distance(1 - @view.team)
    4.times { |suit| inputs << 104 + (4 * places[suit]) + [ 3, suits[suit].digits(2).sum / 2 ].min }
    inputs
  end

  def places(trump)
    [ trump, *[ 3, 2, 0, 1 ].without(trump) ].each_with_index.sort.map(&:last)
  end

  def winner(trick, leader, trump)
    best = trick.each_index.max_by do |index|
      card = trick[index]
      suit = card >> 3
      (suit == trump ? 16 : suit == trick.first >> 3 ? 8 : -8) + (card & 7)
    end
    (leader + best) & 3
  end

  def bid_of(seat)
    @view.bids[(seat - @view.dealer - 1) & 3]
  end

  def step(amount, most)
    amount ? [ most, amount - @view.minimum + 1 ].min : 0
  end

  def distance(team)
    left = [ @view.max_score - @view.scores[team], 1 ].max
    [ (left - 1) / 5, FARTHEST ].min
  end
end
