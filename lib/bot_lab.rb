module BotLab
  Seat = Data.define(:level, :style) do
    def self.parse(text)
      level, style = text.split("-")
      style = Bot::Style[style || :steady]
      new(level: Bot::Level[level == "own" ? style.level : level], style:)
    end

    def brain(random, **view)
      Bot::Brain.new(Bot::View.new(**view, memory: style.memory), level:, style:, random:)
    end
  end

  Hand = Data.define(:declarer, :contract, :points) do
    def scores
      points.each_with_index.map { |points, team| declared_by?(team) && !made? ? -contract : points }
    end

    def lead_of(team)
      scores[team] - scores[1 - team]
    end

    def declared_by?(team)
      declarer & 1 == team
    end

    def made?
      points[declarer & 1] >= contract
    end
  end

  Result = Data.define(:swings, :declared, :made) do
    def mean
      swings.sum / swings.size
    end

    def margin
      1.96 * Math.sqrt(swings.sum { |swing| (swing - mean)**2 }) / swings.size
    end

    def to_s
      format("%+.2f points a hand (give or take %.2f, %d deals). Took the bid %d times and made %d%%, against %d times and %d%%.",
        mean, margin, swings.size, declared[0], percent(0), declared[1], percent(1))
    end

    private

    def percent(side)
      declared[side].zero? ? 0 : 100 * made[side] / declared[side]
    end
  end

  module_function

  def compare(first, second, deals:, seed: 1, workers: Etc.nprocessors)
    results = in_parallel(workers) do |worker|
      random = Random.new((seed * 1000) + worker)
      Array.new((deals.to_f / workers).ceil) { twice(first, second, random) }
    end
    tally(results)
  end

  def play(seats, hands, dealer, random)
    rules = { dealer:, dealer_must_bid: true }
    bid = declarer = nil
    bids = []
    4.times do |index|
      seat = (dealer + 1 + index) & 3
      amount = seats[seat].brain(random, seat:, hand: hands[seat], bid:, declarer:, bids: bids.dup, **rules).bid
      bids << amount
      bid, declarer = amount, seat if amount
    end

    deal = Bot::Deal.new(hands: hands.dup, leader: declarer)
    tricks = []
    until deal.finished?
      view = { seat: deal.seat, hand: deal.hands[deal.seat], bid:, declarer:, bids:, tricks: tricks.dup, trick: deal.trick.dup, leader: deal.leader }
      card = seats[deal.seat].brain(random, **view, **rules).card
      tricks << [ deal.leader, [ *deal.trick, card ] ] if deal.trick.size == 3
      deal.play(card)
    end
    Hand.new(declarer:, contract: bid, points: deal.points)
  end

  def twice(first, second, random)
    hands = shuffled(random)
    dealer = random.rand(4)
    [ play([ first, second ] * 2, hands, dealer, random), play([ second, first ] * 2, hands, dealer, random) ]
  end

  def shuffled(random)
    (0...32).to_a.shuffle(random:).each_slice(8).map { |cards| cards.sum { |card| 1 << card } }
  end

  def tally(results)
    declared = [ 0, 0 ]
    made = [ 0, 0 ]
    swings = results.map do |games|
      games.each_with_index do |hand, team|
        side = hand.declared_by?(team) ? 0 : 1
        declared[side] += 1
        made[side] += 1 if hand.made?
      end
      games.each_with_index.sum { |hand, team| hand.lead_of(team) } / 2.0
    end
    Result.new(swings:, declared:, made:)
  end

  def in_parallel(workers)
    pipes = Array.new(workers) do |worker|
      reader, writer = IO.pipe(binmode: true)
      fork do
        reader.close
        writer.write(Marshal.dump(yield(worker)))
        writer.close
        exit!(0)
      end
      writer.close
      reader
    end
    pipes.flat_map { |reader| Marshal.load(reader.read) }.tap { Process.waitall }
  end
end
