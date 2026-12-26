module GamesHelper
  def seat_name(player, table)
    person_name(table.person_in(player), table)
  end

  def person_name(user, table)
    return t("games.table.former_player") unless user
    return t("games.table.you") if user == table.you.user

    table.names.label(user)
  end

  def chat_data(game)
    {
      chat_url_value: game_messages_path(game),
      chat_reading_url_value: game_message_reading_path(game),
      call_game_value: game.id,
      call_user_value: Current.user.id,
      call_url_value: game_call_path(game),
      call_name_value: game.name,
      call_page_value: game_path(game),
      call_muted_value: t("games.call.muted"),
      call_open_value: t("games.call.open")
    }
  end

  def replacement_options(game, player, friends)
    options = friends.map { |user| [ user.name, user.id ] }
    options << [ t("games.stuck.bot"), "bot" ] if game.bot_can_replace?(player)
    options
  end

  def name_tightness(text)
    longest = text.split(/[\s\-]/).map { |part| part.grapheme_clusters.size }.max.to_i
    "-tight" if longest > 9
  end

  def suit_name(suite)
    t("games.table.suits.#{suite}")
  end

  def card_label(card)
    t("games.table.card", suit: suit_name(card.suite), rank: card.rank)
  end

  def card_face(card)
    card.rank.zero? ? "cards/#{card_portrait(card.suite)}-#{I18n.locale}.svg" : "cards/#{card.suite}-#{card.rank}.svg"
  end

  def card_portrait(suite)
    glasses = suite.in?(%w[brown red]) && Feature.on?(:glasses_cards, Current.user)
    hat = suite == "red" && christmas_hats?
    [ suite, 0, *("glasses" if glasses), *("christmas" if hat) ].join("-")
  end

  def card_face_urls
    Card.suites.keys.product((0..7).to_a).map { |suite, rank| image_path(card_face(Card.new(suite:, rank:))) }
  end

  def hero_cards
    [ [ "blue", 0 ], [ "green", 0 ], [ "brown", -3 ], [ "red", 5 ] ].map do |suite, score_modifier|
      Card.new(suite:, rank: 0, score_modifier:)
    end
  end

  def hero_deck_urls
    Card.suites.keys.product((1..7).to_a).map { |suite, rank| image_path(card_face(Card.new(suite:, rank:))) }
  end

  def other_player_names(game)
    PlayerNames.new(game.players.map(&:user).without(Current.user)).to_sentence
  end

  def team_scores_for(game)
    scores = team_scores(game)
    game.players.find { |player| player.user_id == Current.user.id }&.team == 2 ? [ scores[2], scores[1] ] : [ scores[1], scores[2] ]
  end

  def turn_limit_name(limit)
    time = Game::TURN_TIMES[limit]
    return t("games.turn_limits.none") unless time

    time < 1.day ? t("games.turn_limits.minutes", count: time.in_minutes.to_i) : t("games.turn_limits.days", count: time.in_days.to_i)
  end

  def away_text(game)
    t(game.everyone_away? ? "games.table.waits_for_you" : "games.table.bot_plays_for_you")
  end

  def move_caption(table)
    move = table.move
    return if move.nil? || (move.takes_trick? && table.last_trick_hidden?)

    player = table.seats.map(&:player).push(table.you).find { |seated| seated.id == move.player_id }
    person = move.person_in(player) if player
    you = "#{"_bot" if move.by_bot?}#{"_you" if person == table.you.user}"
    name = person_name(person, table) if player

    case move.kind
    when "bid"
      amount = move.bid_amount
      amount ? t("games.replay.bid#{you}", name:, amount:) : t("games.replay.pass#{you}", name:)
    when "card"
      played = t("games.replay.card#{you}", name:, card: card_label(move.played_card))
      move.takes_trick? ? "#{played} #{trick_taken_text(move, table)}" : played
    when "deal"
      t("games.replay.deal", number: move.state["hand_number"])
    else
      t("games.replay.#{move.kind}")
    end
  end

  def move_sound(move)
    case move&.kind
    when "bid" then move.bid_amount ? "bid" : "pass"
    when "deal", "redeal" then "shuffle"
    when "card" then "card"
    end
  end

  def trick_taken_text(move, table)
    winner = move.person_in(TrickSummary.from_snapshot(table.game, move.state["last_trick"]).winner)
    winner == table.you.user ? t("games.replay.takes_you") : t("games.replay.takes", name: person_name(winner, table))
  end

  def bid_progress(table, points)
    (points / table.high_bid.amount.to_f).clamp(0, 1).round(2)
  end

  def bid_columns(count)
    if count <= 2 then count
    elsif count <= 4 then 2
    elsif count <= 6 then 3
    else 4
    end
  end

  def team_scores(game)
    [ 1, 2 ].index_with { |team| game.round_scores.select { |score| score.team == team }.sum(&:score) }
  end

  def game_status_text(game)
    scores = team_scores(game)
    one = score_text(scores[1])
    two = score_text(scores[2])

    if game.pending? && game.players.size == 4
      t("games.status.ready")
    elsif game.pending?
      t("games.status.waiting", count: game.players.size)
    elsif game.done?
      winner = game.winning_team
      if winner
        loser = winner == 1 ? 2 : 1
        t("games.status.won", team: winner, winner: score_text(scores[winner]), loser: score_text(scores[loser]))
      else
        t("games.status.finished", one:, two:)
      end
    elsif game.ended?
      t("games.status.ended", one:, two:)
    else
      t("games.status.in_progress", status: t("games.status.#{game.status}"), one:, two:)
    end
  end

  def score_text(value)
    value.negative? ? "−#{value.abs}" : value.to_s
  end

  def signed_points(value)
    return "0" if value.to_i.zero?

    value.negative? ? "−#{value.abs}" : "+#{value}"
  end

  def team_side_class(team, current_player = Current.player)
    return unless current_player&.team

    current_player.team == team ? "-us" : "-them"
  end

  def dev_clickable_player_name(player, game: nil, label: nil)
    name = label || (player.is_a?(Player) ? player.user.name : player.name)
    game_id = game&.id || (player.is_a?(Player) ? player.game_id : nil)

    if (Rails.env.development? || Rails.env.test?) && game_id
      user_id = player.is_a?(Player) ? player.user_id : player.id
      button_to name, dev_switch_user_path(user_id: user_id, game_id: game_id),
                class: "dev-clickable-name",
                form: { style: "display: inline;" }
    else
      name
    end
  end
end
