class PlayedHand < ApplicationRecord
  belongs_to :game, optional: true
  has_many :moves, -> { order(:number) }, class_name: "PlayedMove", dependent: :delete_all

  enum :status, { unfinished: 0, played: 1, passed: 2 }

  def self.start!(game)
    seats = game.ordered_players
    cards = game.cards.reload.group_by(&:player_id)

    create!(
      game:,
      number: game.current_round_number,
      dealer: seats.index(game.dealer),
      rules: game.slice(*Game::RULES),
      scores: seats.first(2).map { |seat| game.team_total_score(seat.team) },
      deal: seats.map { |seat| cards.fetch(seat.id, []).map(&:code).sort }
    )
  end

  def self.current(game)
    game.played_hands.unfinished.order(:id).last
  end

  def record!(kind, player:, value:, by_bot: false)
    bot = by_bot ? { bot_version: Bot::VERSION, bot_level: Bot.level_of(player).name, bot_style: Bot.style_of(player) } : {}
    moves.create!(
      kind:, value:,
      number: moves.count + 1,
      seat: seat_of(player),
      user_id: player.user_id,
      actor: PlayedMove.actor_for(player, by_bot:),
      **bot
    )
  end

  def finish!
    bid = game.highest_bid
    points = game.ordered_players.first(2).map { |seat| game.team_round_points(seat.team) }
    update!(status: :played, declarer: seat_of(bid.player), contract: bid.amount, points:)
  end

  private

  def seat_of(player)
    game.ordered_players.index(player)
  end
end
