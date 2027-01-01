module Bot
  VERSION = 5
  STYLES = { "Gérard Bot" => :gambler, "Thérèse Bot" => :sitter, "Réjean Bot" => :doubter, "Lucette Bot" => :steady, "Fernande Bot" => :all_in, "Rosaire Bot" => :odd }.freeze
  NAMES = STYLES.keys.freeze
  ALL_IN = STYLES.key(:all_in)
  ODD = STYLES.key(:odd)
  REGULARS = (NAMES - [ ALL_IN, ODD ]).freeze
  ALL_IN_SWITCH = :all_in_bot
  ODD_SWITCH = :odd_bot
  EXACT_SWITCH = :exact_bots
  EXACT = { expert: :exact, loner: :exact_loner }.freeze

  def self.level_of(player)
    fixed = Rails.configuration.x.bot_level.presence
    return Level[fixed] if fixed

    level = Style[style_of(player)].level
    Level[exact_for?(player.game) ? EXACT.fetch(level, level) : level]
  end

  def self.exact_for?(game)
    !game.public? && game.owner.present? && Feature.on?(EXACT_SWITCH, game.owner)
  end

  def self.free_for(game)
    seated = game.users.reload.select(&:bot?).map(&:name)
    named((guests_for(game) - seated).first || (REGULARS - seated).sample)
  end

  def self.named(name)
    User.bots.find_by(name:) || User.create!(name:, bot: true, email_address: "#{SecureRandom.uuid}@bots.invalid", password: SecureRandom.base58(32))
  end

  def self.guests_for(game)
    [ (ALL_IN if all_in_for?(game)), (ODD if odd_for?(game)) ].compact
  end

  def self.all_in_for?(game)
    !game.public? && game.owner.present? && Feature.on?(ALL_IN_SWITCH, game.owner)
  end

  def self.odd_for?(game)
    people = game.users.reload.reject(&:bot?)
    !game.public? && people.any? && people.all? { |user| Feature.on?(ODD_SWITCH, user) }
  end

  def self.recast(game)
    guests = guests_for(game)
    regulars, special = seats(game).partition { |player| REGULARS.include?(player.user.name) }
    staying, leaving = special.partition { |player| guests.include?(player.user.name) }
    missing = guests - staying.map { |player| player.user.name }

    leaving.each { |player| player.update!(user: missing.any? ? named(missing.shift) : regular_for(game)) }
    regulars.zip(missing).each { |player, name| player.update!(user: named(name)) if name }
    game.users.reset
  end

  def self.send_odd_away(game)
    seat = seats(game).find { |player| player.user.name == ODD }
    seat.update!(user: regular_for(game)) if seat && !odd_for?(game)
  end

  def self.regular_for(game)
    named((REGULARS - game.users.reload.map(&:name)).sample)
  end

  def self.seats(game)
    game.players.includes(:user).select { |player| player.user.bot? }
  end

  def self.style_of(player)
    player.user.bot? ? STYLES.fetch(player.user.name, :steady) : :steady
  end

  def self.take_turn(game)
    return unless game.bot_turn?

    player = game.turn_player

    turn = game.turn_key
    style = Style[style_of(player)]
    brain = Brain.new(View.of(game, player, memory: style.memory), level: level_of(player), style:)
    choice = game.bidding? ? brain.bid : brain.card

    game = Game.find(game.id)
    return unless game.turn_key == turn && game.bot_turn?

    if game.bidding?
      bid = game.place_bid!(player: game.turn_player, amount: choice, by_bot: true)
      raise ActiveRecord::RecordInvalid, bid unless bid.persisted?
    else
      game.play_card!(game.cards.find_by!(suite: choice >> 3, rank: choice & 7), by_bot: true)
    end
  rescue Game::TooLate
    nil
  end
end
