module Bot::Banter
  SPEAKERS = { sitting: %i[ all_in gambler doubter ], all_in: %i[ all_in ], hurry: %i[ all_in ] }.freeze
  HICCUPS = { bid: %w[ hiccup_turn hiccup_bid ], hand: %w[ hiccup_deal hiccup_game ] }.freeze
  HICCUP_LINES = HICCUPS.values.flatten.freeze
  HICCUPS_PER_GAME = 2
  ONE_HICCUP_IN = 8
  LINES = (SPEAKERS.keys.map(&:to_s) + HICCUP_LINES).freeze
  SWITCH = :bot_banter
  LOW_BID = 7
  BIG_HAND = 8
  HIGH_RANKS = [ 6, 7 ].freeze
  NEARLY_ALL_HIGH = 5
  SITTING_PER_GAME = 2
  HANDS_BETWEEN_SITTING = 3
  BIG_BID = 9
  PATIENCE = 20.seconds
  LINES_PER_GAME = 4

  module_function

  def after_bid(game, bid)
    return hiccup(bid.player, :bid) if Bot.style_of(bid.player) == :odd

    pick(game, :all_in, only: [ bid.player_id ]) if bid.amount.to_i >= BIG_BID
  rescue StandardError => error
    Rails.error.report(error, context: { game_id: game.id })
    nil
  end

  def after_hand(game)
    sitter = played_sitting(game)
    line = pick(game, :sitting, only: game.players.where.not(team: sitter.team).ids) if sitter
    line ||= hiccup(game.players.includes(:user).find { |player| Bot.style_of(player) == :odd }, :hand)
    line&.merge(hand_number: game.current_round_number, at: Move.on_screen_at(game) + Move::LAST_TRICK_HOLD / 1000.0)
  rescue StandardError => error
    Rails.error.report(error, context: { game_id: game.id })
    nil
  end

  def played_sitting(game)
    contract = game.highest_bid
    taker = contract.player
    return taker if contract.amount <= LOW_BID && game.team_round_points(taker.team) >= BIG_HAND

    highest = nil
    passers = game.bids.includes(:player).order(:id).select do |bid|
      highest = bid if bid.amount
      bid.amount.nil? && highest&.amount != Game::MAXIMUM_BID && highest&.player&.team != bid.player.team
    end
    passers.map(&:player).find { |player| player.cards.where(rank: HIGH_RANKS).count >= NEARLY_ALL_HIGH }
  end

  def wait_for(game)
    return if game.public? || game.slow? || speakers(game, :hurry).empty?

    HurryJob.set(wait_until: PATIENCE.after([ Move.on_screen_at(game), Time.current ].max)).perform_later(game, game.turn_key)
  end

  def hurry(game, turn)
    game.with_lock do
      player = game.turn_player
      next unless player && game.turn_key == turn && !player.user.bot? && player.watching? && !game.bot_turn?

      say(game, pick(game, :hurry))
    end
  end

  def say_soon(game, line)
    return unless line && heard?(game, line)

    at = line[:at] || Move.on_screen_at(game)
    BanterJob.set(wait_until: [ at, Time.current ].max).perform_later(game, **line.except(:at))
  rescue StandardError => error
    Rails.error.report(error, context: { game_id: game.id })
  end

  def say(game, line)
    return unless line

    game.with_lock { game.messages.create!(line) if game.in_progress? && room_for_more?(game, line) && heard?(game, line) }
  rescue StandardError => error
    Rails.error.report(error, context: { game_id: game.id })
  end

  def hiccup(player, moment)
    { user: player.user, phrase: HICCUPS[moment].sample } if player && hiccups?
  end

  def hiccups?
    rand(ONE_HICCUP_IN).zero?
  end

  def pick(game, phrase, only: nil)
    player = speakers(game, phrase).select { |speaker| only.nil? || only.include?(speaker.id) }.sample
    { user: player.user, phrase: phrase.to_s } if player
  end

  def speakers(game, phrase)
    game.players.includes(:user).select { |player| player.user.bot? && SPEAKERS[phrase].include?(Bot.style_of(player)) }
  end

  def room_for_more?(game, line)
    said = game.messages.from_bots
    hand = line[:hand_number] || game.current_round_number
    return false if said.count >= LINES_PER_GAME || said.where(hand_number: hand).any?
    return said.where(phrase: HICCUP_LINES).count < HICCUPS_PER_GAME if HICCUP_LINES.include?(line[:phrase].to_s)
    return true unless line[:phrase].to_s == "sitting"

    sitting = said.where(phrase: "sitting")
    sitting.count < SITTING_PER_GAME && sitting.where(hand_number: (hand - HANDS_BETWEEN_SITTING + 1)..).none?
  end

  def heard?(game, line)
    return Bot.odd_for?(game) if HICCUP_LINES.include?(line[:phrase].to_s)

    !game.public? && game.users.humans.any? { |user| Feature.on?(SWITCH, user) }
  end

  def unheard_by(user)
    [ *(LINES - HICCUP_LINES unless Feature.on?(SWITCH, user)), *(HICCUP_LINES unless Feature.on?(Bot::ODD_SWITCH, user)) ]
  end
end
