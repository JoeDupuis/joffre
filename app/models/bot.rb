module Bot
  VERSION = 3
  STYLES = { "Gérard Bot" => :gambler, "Thérèse Bot" => :sitter, "Réjean Bot" => :doubter, "Lucette Bot" => :steady }.freeze
  NAMES = STYLES.keys.freeze

  def self.level_of(player)
    Level[Rails.configuration.x.bot_level.presence || Style[style_of(player)].level]
  end

  def self.free_for(game)
    name = (NAMES - game.users.reload.map(&:name)).sample
    User.bots.find_by(name:) || User.create!(name:, bot: true, email_address: "#{SecureRandom.uuid}@bots.invalid", password: SecureRandom.base58(32))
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
