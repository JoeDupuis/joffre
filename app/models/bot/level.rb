Bot::Level = Data.define(:name, :worlds, :bid_worlds, :reads_bids, :imagines) do
  def self.[](name)
    self::ALL.fetch(name.to_sym)
  end
end

Bot::Level::ALL = [
  Bot::Level.new(name: :easy, worlds: 8, bid_worlds: 40, reads_bids: false, imagines: Bot::Instinct),
  Bot::Level.new(name: :medium, worlds: 40, bid_worlds: 80, reads_bids: false, imagines: Bot::Instinct),
  Bot::Level.new(name: :strong, worlds: 200, bid_worlds: 200, reads_bids: true, imagines: Bot::Habits),
  Bot::Level.new(name: :best, worlds: 1000, bid_worlds: 1000, reads_bids: true, imagines: Bot::Habits)
].index_by(&:name).freeze
