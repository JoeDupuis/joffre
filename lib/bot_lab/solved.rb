require "json"

class BotLab::Solved
  Deal = Bot::Deal
  STYLES = %i[steady sitter gambler doubter].freeze
  WANDER = 0.15
  FIRST_TRICK_DEALS = 8

  def initialize(directory:, until_time:, deals: 16, workers: Etc.nprocessors, seed: Time.now.to_i)
    @directory = Pathname(directory)
    @until_time = until_time
    @deals = deals
    @workers = workers
    @seed = seed
  end

  def run
    @directory.mkpath
    BotLab.in_parallel(@workers) do |worker|
      random = Random.new((@seed * 1000) + worker)
      count = 0
      File.open(@directory.join("solved-#{@seed}-#{worker}.jsonl"), "a") do |file|
        while Time.current < @until_time
          file.puts hand(random).to_json
          file.flush
          count += 1
        end
      end
      [ count ]
    end.sum
  end

  def hand(random)
    hands = BotLab.shuffled(random)
    dealer = random.rand(4)
    scores = [ random.rand(0..38), random.rand(0..38) ]
    rules = { dealer:, dealer_must_bid: true, scores: }
    bid, declarer, bids = auction(hands, rules, random)

    deal = Deal.new(hands: hands.dup, leader: declarer)
    tricks = []
    choices = []
    until deal.finished?
      view = Bot::View.new(seat: deal.seat, hand: deal.hands[deal.seat], bid:, declarer:, bids:, tricks: tricks.map(&:dup), trick: deal.trick.dup, leader: deal.leader, **rules)
      legal = cards_of(deal.legal)
      card = random.rand < WANDER ? legal.sample(random:) : Bot::Habits.choose(deal.dup)
      choices << { seat: deal.seat, trick: tricks.size, played: card, **judged(view, deal, legal, random) } if legal.many?
      tricks << [ deal.leader, [ *deal.trick, card ] ] if deal.trick.size == 3
      deal.play(card)
    end
    { hands:, dealer:, scores:, bids:, bid:, declarer:, tricks:, points: deal.points, choices: }
  end

  private

  def auction(hands, rules, random)
    bid = declarer = nil
    bids = []
    4.times do |index|
      seat = (rules[:dealer] + 1 + index) & 3
      view = Bot::View.new(seat:, hand: hands[seat], bid:, declarer:, bids: bids.dup, **rules)
      amount = Bot::Brain.new(view, level: Bot::Level[:veteran], style: Bot::Style[STYLES.sample(random:)], random:).bid
      bids << amount
      bid, declarer = amount, seat if amount
    end
    [ bid, declarer, bids ]
  end

  def judged(view, deal, legal, random)
    count = deal.hands[deal.seat].digits(2).sum == 8 ? FIRST_TRICK_DEALS : @deals
    guesses = Bot::Belief.new(view).worlds(count, random)
    sign = deal.seat.odd? ? 1 : -1
    left = left_to_take(deal)
    shift = deal.seat.odd? ? 0 : left
    { left:,
      guessed: legal.to_h { |card| [ card, guesses.map { |guess| shift + (sign * solve(view, deal, guess, card)) } ] },
      real: legal.to_h { |card| [ card, shift + (sign * solve(view, deal, deal.hands, card)) ] } }
  end

  def solve(view, deal, hands, card)
    trump = deal.trump || card >> 3
    @solved = nil unless @solved_for&.equal?(hands) && @solved_trump == trump
    @solved_for = hands
    @solved_trump = trump
    @solved ||= Bot::Solver.values(trump:, leader: view.leader, trick: view.trick, hands:)
    @solved.fetch(card)
  end

  def left_to_take(deal)
    finished = deal.gone & ~deal.trick.sum { |card| 1 << card }
    deal.hands[deal.seat].digits(2).sum + [ Deal::JOFFRE, Deal::KAISER ].sum { |card| finished[card].zero? ? Deal::WORTH[card] : 0 }
  end

  def cards_of(mask)
    (0...32).select { |card| mask[card] == 1 }
  end
end
