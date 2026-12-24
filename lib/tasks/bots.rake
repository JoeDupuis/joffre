namespace :bots do
  desc "Play two bots against each other on the same cards: A=strong-gambler B=medium DEALS=200"
  task compare: :environment do
    first, second = ENV.fetch("A", "strong"), ENV.fetch("B", "medium")
    puts "#{first} against #{second}: #{BotLab.compare(*[ first, second ].map { |seat| BotLab::Seat.parse(seat) }, deals: ENV.fetch("DEALS", 200).to_i)}"
  end

  desc "Learn from the recorded hands how people bid and play: SAMPLE=500"
  task study: :environment do
    puts BotLab::Study.new(sample: ENV.fetch("SAMPLE", 500).to_i).report
  end
end
