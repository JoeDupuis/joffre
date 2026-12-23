class Bot::View
  Deal = Bot::Deal

  attr_reader :seat, :hand, :bid, :declarer, :insult, :unseen

  def self.of(game, player)
    seats = game.ordered_players
    code = ->(card) { (Card.suites[card.suite] * Deal::RANKS) + card.rank }
    cards = ->(trick) { trick.cards.order(:trick_sequence).to_a }
    high = game.highest_bid
    tricks = game.tricks.where(completed: true).order(:sequence).map(&cards)

    new(
      seat: seats.index(player),
      hand: player.cards.in_hand.sum { |card| 1 << code.(card) },
      bid: high&.amount,
      declarer: high && seats.index(high.player),
      bids_made: game.bids.count,
      tricks: tricks.map { |trick| [ seats.index(trick.first.player), trick.map(&code) ] },
      trick: game.playing? ? cards.(game.current_trick).map(&code) : [],
      leader: (seats.index(game.play_order.first) if game.playing?),
      scores: seats.first(2).map { |seat| game.team_total_score(seat.team) },
      minimum: game.minimum_bid,
      max_score: game.max_score,
      insult: game.insult_penalty? ? Game::INSULT : 0,
      dealer: seats.index(game.dealer),
      dealer_must_bid: game.dealer_must_bid?,
      dealer_can_match: game.dealer_can_match?,
      bidder_wins: game.bidder_wins_double_finish?
    )
  end

  def initialize(seat:, hand:, bid: nil, declarer: nil, tricks: [], trick: [], leader: nil, scores: [ 0, 0 ], bids_made: 4, minimum: 6, max_score: 41, insult: 0, dealer_must_bid: false, dealer_can_match: false, bidder_wins: false, dealer: nil)
    @seat = seat
    @hand = hand
    @bid = bid
    @declarer = declarer
    @tricks = tricks
    @trick = trick
    @leader = leader
    @scores = scores
    @bids_made = bids_made
    @minimum = minimum
    @max_score = max_score
    @insult = insult
    @dealer_must_bid = dealer_must_bid
    @dealer_can_match = dealer_can_match
    @bidder_wins = bidder_wins
    @dealer = dealer
    replay
  end

  def team
    @seat & 1
  end

  def on_table
    @trick.sum { |card| 1 << card }
  end

  def guess(random)
    loop do
      hands = try_guess(random)
      return hands if hands
    end
  end

  def deal(hands)
    Deal.new(hands:, leader: @leader, declarer: @declarer, trump: @trump, trick: @trick, points: @points.dup, gone: @gone, insult: @insult)
  end

  def bid_options
    passes = must_bid?(@seat) && @bid.nil? ? [] : [ nil ]
    passes + (minimum_after(@bid, @seat)..Game::MAXIMUM_BID).first(4)
  end

  def minimum_after(high, seat)
    return @minimum if high.nil?

    @dealer_can_match && seat == @dealer ? high : high + 1
  end

  def must_bid?(seat)
    @dealer_must_bid && seat == @dealer
  end

  def bidders_after
    (@seat + 1..@seat + 3 - @bids_made).map { |seat| seat & 3 }
  end

  def game_won(ours, theirs, bidding_team)
    ours += @scores[team]
    theirs += @scores[1 - team]
    return 0 if ours < @max_score && theirs < @max_score
    return bidding_team == team ? 1 : -1 if @bidder_wins && ours >= @max_score && theirs >= @max_score

    ours <=> theirs
  end

  private

  def replay
    @trump = nil
    @points = [ 0, 0 ]
    @gone = 0
    @voids = Array.new(4) { [ false ] * 4 }
    played = Array.new(4, 0)
    [ *@tricks, [ @leader, @trick ] ].each do |leader, cards|
      next if cards.empty?

      @trump ||= cards.first >> 3
      cards.each_with_index do |card, index|
        seat = (leader + index) & 3
        played[seat] += 1
        @gone |= 1 << card
        @voids[seat][cards.first >> 3] = true if card >> 3 != cards.first >> 3
      end
      next unless cards.size == 4

      finished = Deal.new(hands: [ 0 ] * 4, leader:, trump: @trump, trick: cards.first(3), insult: @insult)
      finished.hands[(leader + 3) & 3] = 1 << cards.last
      finished.play(cards.last)
      @points = @points.zip(finished.points).map(&:sum)
    end
    @sizes = played.map { |count| 8 - count }
    @unseen = Deal::FULL_DECK & ~(@gone | @hand)
    @hidden = (0...32).select { |card| @unseen[card] == 1 }
    @others = (0...4).to_a - [ @seat ]
    @homes = Array.new(4) { |suit| @others.reject { |seat| @voids[seat][suit] } }
  end

  def try_guess(random)
    room = @sizes.dup
    hands = [ 0 ] * 4
    hands[@seat] = @hand
    @hidden.shuffle(random:).sort_by { |card| @homes[card >> 3].size }.each do |card|
      homes = @homes[card >> 3]
      pick = random.rand(homes.sum { |seat| room[seat] }.nonzero? || (return nil))
      seat = homes.find { |home| (pick -= room[home]).negative? }
      room[seat] -= 1
      hands[seat] |= 1 << card
    end
    hands
  end
end
