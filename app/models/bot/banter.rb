module Bot::Banter
  SPEAKERS = { sitting: %i[ all_in gambler doubter ], all_in: %i[ all_in ], hurry: %i[ all_in ] }.freeze
  LINES = SPEAKERS.keys.map(&:to_s).freeze
  SWITCH = :bot_banter
  PASSES_PER_LINE = 8
  BIG_BID = 9
  PATIENCE = 20.seconds
  LINES_PER_GAME = 4

  module_function

  def after_bid(game, bid)
    passed = game.bids.where(amount: nil).pluck(:player_id)
    highest = game.bids.maximum(:amount)

    if bid.amount.nil?
      pick(game, :sitting, except: passed) if highest != Game::MAXIMUM_BID && lucky?
    elsif bid.amount >= BIG_BID
      pick(game, :all_in, only: bid.player_id)
    elsif bid.amount == game.minimum_bid && passed.size == Game::SEATS - 1
      pick(game, :sitting, except: [ bid.player_id ])
    end
  rescue StandardError => error
    Rails.error.report(error, context: { game_id: game.id })
    nil
  end

  def wait_for(game)
    return if game.slow? || speakers(game, :hurry).empty?

    HurryJob.set(wait_until: PATIENCE.after([ Move.on_screen_at(game), Time.current ].max)).perform_later(game, game.turn_key)
  end

  def hurry(game, turn)
    player = game.turn_player
    return unless player && game.turn_key == turn && !player.user.bot? && player.watching? && !game.bot_turn?

    say(game, pick(game, :hurry))
  end

  def say_soon(game, line)
    return unless line && heard?(game)

    BanterJob.set(wait_until: [ Move.on_screen_at(game), Time.current ].max).perform_later(game, **line)
  rescue StandardError => error
    Rails.error.report(error, context: { game_id: game.id })
  end

  def say(game, line)
    return unless line

    game.with_lock { game.messages.create!(line) if game.in_progress? && room_for_more?(game) && heard?(game) }
  rescue StandardError => error
    Rails.error.report(error, context: { game_id: game.id })
  end

  def lucky?
    rand(PASSES_PER_LINE).zero?
  end

  def pick(game, phrase, except: [], only: nil)
    player = speakers(game, phrase).reject { |speaker| except.include?(speaker.id) || (only && speaker.id != only) }.sample
    { user: player.user, phrase: phrase.to_s } if player
  end

  def speakers(game, phrase)
    game.players.includes(:user).select { |player| player.user.bot? && SPEAKERS[phrase].include?(Bot.style_of(player)) }
  end

  def room_for_more?(game)
    said = game.messages.from_bots
    said.count < LINES_PER_GAME && said.where(hand_number: game.current_round_number).none?
  end

  def heard?(game)
    game.users.humans.any? { |user| Feature.on?(SWITCH, user) }
  end
end
