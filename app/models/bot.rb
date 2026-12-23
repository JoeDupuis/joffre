module Bot
  NAMES = [ "Gérard Bot", "Thérèse Bot", "Réjean Bot", "Lucette Bot" ].freeze

  def self.free_for(game)
    name = (NAMES - game.users.reload.map(&:name)).sample
    User.bots.find_by(name:) || User.create!(name:, bot: true, email_address: "#{SecureRandom.uuid}@bots.invalid", password: SecureRandom.base58(32))
  end

  def self.take_turn(game)
    player = game.turn_player
    return unless player&.user&.bot?

    turn = game.turn_key
    brain = Brain.new(View.of(game, player))
    choice = game.bidding? ? brain.bid : brain.card

    game = Game.find(game.id)
    return unless game.turn_key == turn && game.turn_player&.user&.bot?

    if game.bidding?
      bid = game.place_bid!(player: game.turn_player, amount: choice)
      raise ActiveRecord::RecordInvalid, bid unless bid.persisted?
    else
      game.play_card!(game.cards.find_by!(suite: choice >> 3, rank: choice & 7))
    end
  end
end
