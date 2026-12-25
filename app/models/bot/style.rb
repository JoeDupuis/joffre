Bot::Style = Data.define(:name, :nerve, :raises, :lead_taste, :jump, :slips, :level) do
  def self.[](name)
    self::ALL.fetch(name.to_sym)
  end

  def initialize(name:, nerve: 0..0, raises: 4, lead_taste: 0, jump: 0, slips: 0, level: :expert)
    super
  end

  def nerve_today(random)
    nerve.begin + (random.rand * (nerve.end - nerve.begin))
  end
end

Bot::Style::ALL = [
  Bot::Style.new(name: :steady),
  Bot::Style.new(name: :sitter, nerve: -1.5..-0.5, level: :simple),
  Bot::Style.new(name: :gambler, nerve: 0..1.6, jump: 0.9, level: :veteran),
  Bot::Style.new(name: :doubter, nerve: -1.8..1.5, raises: 3, level: :loner),
  Bot::Style.new(name: :all_in, nerve: 1.5..4.5, raises: 8, jump: 1.5),
  Bot::Style.new(name: :odd, nerve: -0.5..1, slips: 0.05, level: :veteran)
].index_by(&:name).freeze
