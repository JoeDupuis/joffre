class TrickSummary
  attr_reader :cards, :winner, :value

  def self.from_trick(trick)
    return unless trick

    new(cards: trick.cards.includes(player: :user).order(:trick_sequence).to_a, winner: trick.winner, value: trick.value)
  end

  def self.from_snapshot(game, snapshot)
    return if snapshot.blank? || snapshot["cards"].blank?

    players = game.players.includes(:user).index_by(&:id)
    cards = snapshot["cards"].map do |card|
      Card.new(player: players[card["player_id"]], suite: card["suite"], rank: card["rank"])
    end
    new(cards:, winner: players[snapshot["winner_id"]], value: snapshot["value"])
  end

  def self.snapshot(trick)
    {
      "winner_id" => trick.winner_id,
      "value" => trick.value,
      "cards" => trick.cards.order(:trick_sequence).map { |card| { "player_id" => card.player_id, "suite" => card.suite, "rank" => card.rank } }
    }
  end

  def initialize(cards:, winner:, value:)
    @cards = cards
    @winner = winner
    @value = value
  end
end
