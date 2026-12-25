Bot::Style = Data.define(:name, :nerve, :raises, :lead_taste) do
  def self.[](name)
    self::ALL.fetch(name.to_sym)
  end

  def initialize(name:, nerve: 0..0, raises: 4, lead_taste: 0)
    super
  end

  def nerve_today(random)
    nerve.begin + (random.rand * (nerve.end - nerve.begin))
  end
end

Bot::Style::ALL = [
  Bot::Style.new(name: :steady),
  Bot::Style.new(name: :sitter, nerve: -1.5..-0.3, raises: 3, lead_taste: 0.05),
  Bot::Style.new(name: :gambler, nerve: 0.3..1.8, lead_taste: 0.08),
  Bot::Style.new(name: :doubter, nerve: -1.5..0.5, raises: 2, lead_taste: -0.05)
].index_by(&:name).freeze
