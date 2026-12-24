Bot::Style = Data.define(:name, :nerve, :raises, :wander, :lead_taste) do
  def self.[](name)
    self::ALL.fetch(name.to_sym)
  end

  def initialize(name:, nerve: 0..0, raises: 4, wander: 0.15, lead_taste: 0)
    super
  end

  def nerve_today(random)
    nerve.begin + (random.rand * (nerve.end - nerve.begin))
  end
end

Bot::Style::ALL = [
  Bot::Style.new(name: :steady),
  Bot::Style.new(name: :sitter, nerve: -3.0..-1.0, raises: 2, lead_taste: 0.05),
  Bot::Style.new(name: :gambler, nerve: 0.8..2.4, lead_taste: 0.08),
  Bot::Style.new(name: :doubter, nerve: -4.0..0.5, raises: 1, lead_taste: -0.05)
].index_by(&:name).freeze
