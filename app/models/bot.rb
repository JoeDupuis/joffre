module Bot
  VERSION = 3
  STYLES = { "Gérard Bot" => :gambler, "Thérèse Bot" => :sitter, "Réjean Bot" => :doubter, "Lucette Bot" => :steady, "Fernande Bot" => :all_in }.freeze
  NAMES = STYLES.keys.freeze
  ALL_IN = STYLES.key(:all_in)
  REGULARS = (NAMES - [ ALL_IN ]).freeze
  ALL_IN_SWITCH = :all_in_bot

  def self.level_of(player)
    Level[Rails.configuration.x.bot_level.presence || Style[style_of(player)].level]
  end

  def self.free_for(game)
    seated = game.users.reload.select(&:bot?).map(&:name)
    name = all_in_for?(game) && seated.exclude?(ALL_IN) ? ALL_IN : (REGULARS - seated).sample
    User.bots.find_by(name:) || User.create!(name:, bot: true, email_address: "#{SecureRandom.uuid}@bots.invalid", password: SecureRandom.base58(32))
  end

  def self.all_in_for?(game)
    !game.public? && game.owner.present? && Feature.on?(ALL_IN_SWITCH, game.owner)
  end

  def self.recast(game)
    bots = game.players.includes(:user).select { |player| player.user.bot? }
    all_in = bots.find { |player| player.user.name == ALL_IN }
    return if all_in_for?(game) == all_in.present?

    (all_in || bots.first)&.update!(user: free_for(game))
    game.users.reset
  end

  def self.style_of(player)
    player.user.bot? ? STYLES.fetch(player.user.name, :steady) : :steady
  end

  def self.take_turn(game)
    return unless game.bot_turn?

    player = game.turn_player

    turn = game.turn_key
    brain = Brain.new(View.of(game, player), level: level_of(player), style: Style[style_of(player)])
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
