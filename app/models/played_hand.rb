class PlayedHand < ApplicationRecord
  belongs_to :game, optional: true
  has_many :moves, -> { order(:number) }, class_name: "PlayedMove", dependent: :delete_all

  COPIED_AT_ONCE = 500

  enum :status, { unfinished: 0, played: 1, passed: 2 }

  scope :over, -> { left_joins(:game).where.not(status: :unfinished).or(left_joins(:game).where(games: { status: [ nil, :ended ] })) }

  def self.copy_finished
    over.where(copied_at: nil).order(:id).limit(COPIED_AT_ONCE).includes(:moves).each do |hand|
      hand.update_columns(copied_at: Time.current) if Tracing.keep("hands") { hand.record }
    end
  end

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

  def self.bidders_in(game)
    PlayedMove.bid.includes(:user).joins(:played_hand).merge(played.where(game:))
      .where("played_moves.seat = played_hands.declarer")
      .select("played_moves.*, played_hands.number AS hand_number")
      .to_h { |move| [ move.hand_number, move.user ] }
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

  def record
    {
      time: created_at.utc.iso8601(3),
      table: ("#{game_id}-#{number}" if game_id),
      hand: id,
      game: game_id,
      number:, status:, dealer:, scores:, declarer:, contract:, points:, rules:,
      deal: deal.map { |codes| codes.map { |code| Card.name_of(code) } },
      moves: moves.map(&:record)
    }.compact
  end

  private

  def seat_of(player)
    game.ordered_players.index(player)
  end
end
