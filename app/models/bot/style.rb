Bot::Style = Data.define(:name, :nerve, :raises, :lead_taste, :jump, :slips, :memory, :all_or_nothing, :level) do
  def self.[](name)
    self::ALL.fetch(name.to_sym)
  end

  def initialize(name:, nerve: 0..0, raises: 4, lead_taste: 0, jump: 0, slips: 0, memory: Bot::View::EVERY_TRICK, all_or_nothing: false, level: :expert)
    super
  end

  def nerve_today(random)
    nerve.begin + (random.rand * (nerve.end - nerve.begin))
  end
end

Bot::Style::ALL = [
  Bot::Style.new(name: :steady),
  Bot::Style.new(name: :sitter, nerve: -1.5..-0.5, memory: 1, level: :simple),
  Bot::Style.new(name: :gambler, nerve: 0..1.6, jump: 0.9, memory: 3, level: :veteran),
  Bot::Style.new(name: :doubter, nerve: -1.8..1.5, raises: 3, memory: 3, level: :loner),
  Bot::Style.new(name: :all_in, nerve: 1.5..4.5, raises: 8, jump: 1.5, all_or_nothing: true),
  Bot::Style.new(name: :odd, nerve: -0.5..1, slips: 0.05, memory: 3, level: :veteran)
].index_by(&:name).freeze
