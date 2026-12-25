class TurnNotificationJob < ApplicationJob
  self.enqueue_after_transaction_commit = true

  RECHECK_AFTER = Player::PRESENCE_WINDOW
  MAX_RECHECKS = 4

  queue_as :default
  discard_on ActiveJob::DeserializationError

  def perform(player, turn = nil, rechecks = 0)
    game = player.game
    return unless PushSubscription.enabled?
    return unless game.turn_player == player
    return if turn && turn != game.turn_key
    return if player.away?
    if player.watching? && rechecks < MAX_RECHECKS
      return self.class.set(wait: RECHECK_AFTER).perform_later(player, game.turn_key, rechecks + 1)
    end

    player.user.push(**notification_for(player, game))
  end

  private

  def notification_for(player, game)
    I18n.with_locale(player.user.notification_locale) do
      {
        title: I18n.t("notifications.turn.title", game: game.name),
        body: [ I18n.t("notifications.turn.#{turn_kind(game)}"), time_line(game), unread_line(player) ].compact.join(" "),
        path: Rails.application.routes.url_helpers.game_path(game),
        tag: "game-#{game.id}"
      }
    end
  end

  def time_line(game)
    I18n.t("notifications.turn.soon", time: ApplicationController.helpers.turn_limit_name(game.turn_limit)) if game.short_turns?
  end

  def unread_line(player)
    count = player.game.messages.unread_by(player.user).count
    I18n.t("notifications.turn.messages", count:) if count.positive?
  end

  def turn_kind(game)
    if game.bidding?
      game.bids.none? && game.round_scores.any? ? :new_hand : :bid
    else
      :play
    end
  end
end
