class Matchmaking
  PACES = Game::TURN_TIMES.keys.freeze
  STILL_WAITING = 3.minutes
  WAITING_WITH_ALERTS = 30.minutes
  STILL_PLAYING = 2.minutes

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

  def bot_seat_for?(user)
    game_with_bot_seat(user).present?
  end

  def table_of(user)
    waiting_tables.find { |table| table.players.any? { |player| player.user_id == user.id } }
  end

  def seat!(user, avoiding: [])
    Game.transaction do
      release_empty_chairs!
      table = table_of(user)
      next table if table

      table = open_tables.find { |open_table| welcomes?(open_table, user) } || game_with_bot_seat(user, avoiding:)
      next table.tap { table.take_bot_seat!(user) } if table&.in_progress?

      (table || Game.create!(public: true, turn_limit: pace)).tap { |open_table| open_table.sit_down!(user) }
    end
  end

  def give_up_seat!(game, user)
    Game.transaction do
      game.give_up_seat!(user)
      bring_tables_together!
    end
  end

  def answer!(game, user, agreed)
    Game.transaction do
      game.answer_proposal!(user, agreed)
      bring_tables_together!
    end
  end

  def tidy!
    Game.transaction do
      release_empty_chairs!
      waiting_tables.each(&:start_if_due!)
      bring_tables_together!
    end
  end

  private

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
    game.players.none? { |player| player.user_id == user.id }
  end

  def here?(player)
    pace == "slow" ? !player.user.gone? : player.waiting_at.present? && player.waiting_at > STILL_WAITING.ago
  end

  def coming_back?(player)
    player.waiting_at.present? && player.waiting_at > WAITING_WITH_ALERTS.ago && player.user.push_subscriptions.any?
  end

  def still_playing?(player)
    return false if player.user.bot?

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

      movers.each { |player| player.move_to!(biggest) }
      smallest.reload.destroy!
    end
  end
end
