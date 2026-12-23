class TrickSummary
  attr_reader :cards, :winner, :value, :insulted_team

  def self.from_trick(trick)
    return unless trick

    new(cards: trick.cards.includes(player: :user).order(:trick_sequence).to_a, winner: trick.winner, value: trick.value, insulted_team: trick.insulted_team)
  end

  def self.from_snapshot(game, snapshot)
    return if snapshot.blank? || snapshot["cards"].blank?

    players = game.players.includes(:user).index_by(&:id)
    cards = snapshot["cards"].map do |card|
      Card.new(player: players[card["player_id"]], suite: card["suite"], rank: card["rank"])
    end
    new(cards:, winner: players[snapshot["winner_id"]], value: snapshot["value"], insulted_team: snapshot["insulted_team"])
  end

  def self.snapshot(trick)
    {
      "winner_id" => trick.winner_id,
      "value" => trick.value,
      "insulted_team" => trick.insulted_team,
      "cards" => trick.cards.order(:trick_sequence).map { |card| { "player_id" => card.player_id, "suite" => card.suite, "rank" => card.rank } }
    }
  end

  def initialize(cards:, winner:, value:, insulted_team: nil)
    @cards = cards
    @winner = winner
    @value = value
    @insulted_team = insulted_team
  end
end
