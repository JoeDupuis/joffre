class Move < ApplicationRecord
  KEPT = 80
  HOLDS = { deal: 1000, redeal: 1800, bid: 850, contract: 1000, card: 750, over: 0 }.freeze
  TRICK_HOLD = 2000
  LAST_TRICK_HOLD = 2600
  RESULT_HOLD = 30_000
  LONGEST_QUEUE = 8

  belongs_to :game
  belongs_to :player, optional: true

  enum :kind, { deal: 0, redeal: 1, bid: 2, contract: 3, card: 4, over: 5 }

  validates :number, presence: true, uniqueness: { scope: :game_id }

  def self.record!(game, kind, player: nil, by_bot: false)
    number = (game.moves.maximum(:number) || 0) + 1
    by_bot &&= !player.user.bot?
    game.moves.create!(number:, kind:, player:, by_bot:, state: snapshot(game))
    game.players.where(id: player).update_all(seen_move: number) if player && !by_bot
    game.moves.where(number: ..(number - KEPT)).delete_all
  end

  def self.snapshot(game)
    trick = game.playing? ? game.current_trick.cards.order(:trick_sequence).to_a : []
    completed = TrickSummary.snapshot(game.last_completed_trick) if game.playing? && !game.first_trick?

    {
      status: game.status,
      hand_number: game.current_round_number,
      dealer_id: game.dealer.id,
      users: game.ordered_players.to_h { |player| [ player.id, player.user_id ] },
      turn_id: (game.turn_player&.id unless game.between_turns?),
      trump: (game.trump_suit if game.playing?),
      scores: [ 1, 2 ].index_with { |team| game.team_total_score(team) },
      points: [ 1, 2 ].index_with { |team| game.team_round_points(team) },
      bids: game.bids.reload.map { |bid| { player_id: bid.player_id, amount: bid.amount } },
      hands: game.cards.in_hand.order(:suite, :rank).group_by(&:player_id).transform_values { |cards| cards.map { |card| { suite: card.suite, rank: card.rank } } },
      trick: trick.map { |card| { player_id: card.player_id, suite: card.suite, rank: card.rank } },
      trick_number: game.tricks.where(completed: true).count + 1,
      last_trick: (game.playing? ? (completed if trick.empty?) : game.last_hand_trick),
      previous_trick: (completed if trick.any?)
    }
  end

  def self.on_screen_at(game)
    moves = game.moves.order(number: :desc).limit(LONGEST_QUEUE).reverse
    free = moves.first&.created_at || Time.current
    moves.each_with_index do |move, index|
      free = [ free, move.created_at ].max
      if move.shows_result?
        free += RESULT_HOLD / 1000.0
      elsif index < moves.size - 1
        free += move.hold / 1000.0
      end
    end
    free
  end

  def shows_result?
    deal? && state["hand_number"] > 1
  end

  def hold
    return HOLDS.fetch(kind.to_sym) unless takes_trick?

    state["hands"].empty? ? LAST_TRICK_HOLD : TRICK_HOLD
  end

  def takes_trick?
    card? && state["last_trick"].present?
  end

  def played_card
    return unless card?

    played = takes_trick? ? state.dig("last_trick", "cards") : state["trick"]
    Card.new(suite: played.last["suite"], rank: played.last["rank"])
  end

  def person_in(player)
    user_id = state.fetch("users", {}).fetch(player.id.to_s, player.user_id)
    user_id == player.user_id ? player.user : User.find_by(id: user_id)
  end

  def bid_amount
    state["bids"].find { |bid| bid["player_id"] == player_id }&.fetch("amount")
  end
end
