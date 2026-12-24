class Matchmaking
  PACES = Game::TURN_TIMES.keys.freeze
  STILL_WAITING = 3.minutes
  WAITING_WITH_ALERTS = 30.minutes
  STILL_PLAYING = 2.minutes

  EMPTY_TABLE_KEPT = 1.hour

  attr_reader :pace

  def self.all
    PACES.map { |pace| new(pace) }
  end

  def initialize(pace)
    raise ArgumentError, "Unknown pace" unless PACES.include?(pace)

    @pace = pace
  end

  def waiting_for(user)
    open_tables.select { |table| welcomes?(table, user) }.sum { |table| table.players.count { |player| here?(player) } }
  end

  def bot_seat_for?(user, avoiding: [])
    game_with_bot_seat(user, avoiding:).present?
  end

  def table_of(user)
    waiting_tables.find { |table| table.players.any? { |player| player.user_id == user.id } }
  end

  def seat!(user, avoiding: [])
    Game.transaction do
      release_empty_chairs!
      table = table_of(user)
      next table if table

      open, unattended = open_tables.select { |open_table| welcomes?(open_table, user) }.partition { |open_table| attended?(open_table) }
      game = game_with_bot_seat(user, avoiding:) if open.none?
      next game.tap { game.take_bot_seat!(user) } if game

      sit_down_at!(open.first || unattended.first, user)
    end
  end

  def give_up_seat!(game, user)
    Game.transaction do
      raise ArgumentError, "Game is over" if game.over?

      game.give_up_seat!(user)
      bring_tables_together!
    end
  end

  def answer!(game, user, agreed)
    Game.transaction do
      next game.agree_to_bots!(user) if agreed

      game.decline_bots!(user)
      sit_down_at!(open_tables.find { |table| table.starts_at.nil? && welcomes?(table, user) }, user)
      bring_tables_together!
    end
  end

  def tidy!
    Game.transaction do
      release_empty_chairs!
      waiting_tables.each(&:start_if_due!)
      bring_tables_together!
      abandoned_tables.destroy_all
    end
  end

  private

  def sit_down_at!(table, user)
    (table || Game.create!(public: true, turn_limit: pace)).tap { |open_table| open_table.sit_down!(user) }
  end

  def attended?(table)
    table.players.any? { |player| here?(player) }
  end

  def abandoned_tables
    Game.for_everyone.ended.where(turn_limit: pace, updated_at: ..EMPTY_TABLE_KEPT.ago).where.missing(:players)
  end

  def waiting_tables
    Game.for_everyone.pending.where(turn_limit: pace).includes(players: :user).order(:id).to_a
  end

  def open_tables
    waiting_tables.select { |table| table.players.size < Game::SEATS }.sort_by { |table| [ -table.players.size, table.id ] }
  end

  def game_with_bot_seat(user, avoiding: [])
    Game.for_everyone.where(turn_limit: pace, status: [ :bidding, :playing ]).where.not(id: avoiding).includes(players: :user).order(id: :desc).find do |game|
      game.players.any? { |player| player.user.bot? } && welcomes?(game, user) && game.players.any? { |player| still_playing?(player) }
    end
  end

  def welcomes?(game, user)
    game.players.none? { |player| player.user_id == user.id } && !game.kept_apart_from?(user)
  end

  def here?(player)
    pace == "slow" ? !player.user.gone? : player.waiting_at.present? && player.waiting_at > STILL_WAITING.ago
  end

  def coming_back?(player)
    player.waiting_at.present? && player.waiting_at > WAITING_WITH_ALERTS.ago && player.user.push_subscriptions.any?
  end

  def still_playing?(player)
    return false if player.user.bot? || player.away?

    pace == "slow" ? !player.user.gone? : player.last_seen_at.present? && player.last_seen_at > STILL_PLAYING.ago
  end

  def release_empty_chairs!
    waiting_tables.each do |table|
      table.players.reject { |player| here?(player) || coming_back?(player) }.each { |player| table.give_up_seat!(player.user) if table.pending? }
    end
  end

  def bring_tables_together!
    loop do
      tables = open_tables.reject(&:starts_at)
      biggest, smallest = tables.first, tables.last
      break if tables.size < 2 || biggest.players.size + smallest.players.size > Game::SEATS

      movers = smallest.players.sort_by(&:id)
      break unless movers.all? { |player| welcomes?(biggest, player.user) }

      movers.each do |player|
        player.destroy!
        biggest.sit_down!(player.user, known: movers.map(&:user), **player.slice(:waiting_at, :last_seen_at).symbolize_keys)
      end
      smallest.reload.update!(status: :ended)
    end
  end
end
