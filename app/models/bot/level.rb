Bot::Level = Data.define(:name, :worlds, :bid_worlds, :reads_bids, :imagines, :trust) do
  def self.[](name)
    self::ALL.fetch(name.to_sym)
  end

  def initialize(name:, worlds: 0, bid_worlds: 0, reads_bids: true, imagines: Bot::Habits, trust: 0)
    super
  end

  def imagines?
    worlds.positive?
  end

  def without_experience
    imagines? ? with(trust: 0, bid_worlds: worlds) : self.class[:strong]
  end
end

Bot::Level::ALL = [
  Bot::Level.new(name: :easy, worlds: 8, bid_worlds: 40, reads_bids: false, imagines: Bot::Instinct),
  Bot::Level.new(name: :medium, worlds: 40, bid_worlds: 80, reads_bids: false, imagines: Bot::Instinct),
  Bot::Level.new(name: :strong, worlds: 200, bid_worlds: 200),
  Bot::Level.new(name: :best, worlds: 1000, bid_worlds: 1000),
  Bot::Level.new(name: :veteran, trust: 1),
  Bot::Level.new(name: :expert, worlds: 200, trust: 1)
].index_by(&:name).freeze
