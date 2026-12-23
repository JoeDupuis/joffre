module GamesHelper
  SEAT_NAME_LENGTH = 14
  FIGURE_PIPS = {
    "blue" => { medallion: "M100,43.5 L106.5,55 H93.5 Z" },
    "green" => { medallion: "M94.5,50 A5.5,5.5 0 1 0 105.5,50 A5.5,5.5 0 1 0 94.5,50 Z" },
    "brown" => { medallion: "M95,45 H105 V55 H95 Z" },
    "red" => { medallion: "M100,44 L106,50 L100,56 L94,50 Z" }
  }.freeze

  def game_password_field(form, method, **options)
    form.text_field method, value: nil, autocomplete: "off", autocapitalize: "off", spellcheck: false, class: "-masked", **options
  end

  def seat_name(player, table)
    return t("games.table.you") if player == table.you

    truncate(player.user.name.squish, length: SEAT_NAME_LENGTH, omission: "…")
  end

  def seat_initial(player)
    player.user.name.strip.first.to_s.upcase
  end

  def suit_name(suite)
    t("games.table.suits.#{suite}")
  end

  def card_label(card)
    t("games.table.card", suit: suit_name(card.suite), rank: card.rank)
  end

  def figure_letter_spacing(name)
    name.length > 7 ? 1.6 : 2.6
  end

  def hero_cards
    [ [ "blue", 0 ], [ "green", 0 ], [ "brown", -3 ], [ "red", 5 ] ].map do |suite, score_modifier|
      Card.new(suite:, rank: 0, score_modifier:)
    end
  end

  def other_player_names(game)
    game.players.reject { |player| player.user_id == Current.user.id }.map { |player| player.user.name }.to_sentence
  end

  def team_scores_for(game)
    scores = team_scores(game)
    game.players.find { |player| player.user_id == Current.user.id }&.team == 2 ? [ scores[2], scores[1] ] : [ scores[1], scores[2] ]
  end

  def bid_progress(table)
    bid = table.high_bid
    (table.round_points(bid.player.team) / bid.amount.to_f).clamp(0, 1).round(2)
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
