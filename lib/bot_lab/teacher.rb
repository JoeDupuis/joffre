class BotLab::Teacher
  Habits = Bot::Habits
  Lesson = Data.define(:traits, :values)
  RATE = 0.15
  ROUNDS = 12

  def initialize(hands:, seed: 1, workers: Etc.nprocessors)
    @hands = hands
    @seed = seed
    @workers = workers
  end

  def learn(weights = Habits::LEARNED.map { |weight| weight / 100.0 })
    weights = weights.dup
    random = Random.new(@seed)
    taught, checked = lessons.partition.with_index { |_, index| index % 10 != 0 }
    before = regret(weights, checked)
    ROUNDS.times do |round|
      taught.shuffle(random:).each { |lesson| practise(weights, lesson, RATE / (1 + round)) }
    end
    [ weights, before, regret(weights, checked) ]
  end

  def self.save(weights)
    split = Habits::SITUATIONS * Habits::CARDS
    rows = { cards: weights.first(split).each_slice(Habits::CARDS), suits: weights.drop(split).each_slice(Habits::SUITS) }
    lines = rows.map { |name, slices| "#{name.to_json}:[\n#{slices.map { |row| row.map { |weight| (weight * 100).round }.to_json }.join(",\n")}\n]" }
    Habits::FILE.write("{#{lines.join(",\n")}}\n")
  end

  def lessons
    @lessons ||= BotLab.in_parallel(@workers) do |worker|
      random = Random.new((@seed * 1000) + worker)
      seen = []
      seat = Listener.new(level: Bot::Level[:strong], style: Bot::Style[:steady], lessons: seen)
      (@hands.to_f / @workers).ceil.times { BotLab.play([ seat ] * 4, BotLab.shuffled(random), random.rand(4), random) }
      seen
    end
  end

  private

  def practise(weights, lesson, rate)
    chances = lesson.traits.map { |card, suit| Math.exp(weights[card] + weights[suit]) }
    total = chances.sum
    chances.map! { |chance| chance / total }
    expected = chances.zip(lesson.values).sum { |chance, value| chance * value }
    lesson.traits.each_with_index do |(card, suit), index|
      step = rate * chances[index] * (lesson.values[index] - expected)
      weights[card] += step
      weights[suit] += step / 2
    end
  end

  def regret(weights, lessons)
    lessons.sum { |lesson| -lesson.values[lesson.traits.each_index.max_by { |index| lesson.traits[index].sum { |trait| weights[trait] } }] } / lessons.size
  end

  Listener = Data.define(:level, :style, :lessons) do
    def brain(random, **view)
      view = Bot::View.new(**view, max_score: nil)
      brain = Bot::Brain.new(view, level:, style:, random:)
      listen(brain, view) if view.trump
      brain
    end

    def listen(brain, view)
      lessons = self.lessons
      brain.define_singleton_method(:card_values) do
        super().tap do |values|
          next if values.one?

          deal = view.deal([ 0 ] * 4)
          deal.hands[view.seat] = view.hand
          unseen = Bot::Habits.unseen(deal)
          situation = Bot::Habits.situation(deal, unseen)
          traits = values.keys.map { |card| [ Bot::Habits.card_trait(deal, unseen, situation, card), Bot::Habits.suit_trait(deal, unseen, situation, card) ] }
          lessons << Lesson.new(traits:, values: values.values.map { |value| value - values.values.max })
        end
      end
    end
  end
end
