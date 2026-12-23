class TurnNotificationJob < ApplicationJob
  self.enqueue_after_transaction_commit = true

  RECHECK_AFTER = 45.seconds

  queue_as :default
  discard_on ActiveJob::DeserializationError

  def perform(player, turn = nil)
    game = player.game
    return unless PushSubscription.enabled?
    return unless game.turn_player == player
    return if turn && turn != game.turn_key
    return self.class.set(wait: RECHECK_AFTER).perform_later(player, game.turn_key) if player.watching?

    player.user.push(**notification_for(player, game))
  end

  private

  def notification_for(player, game)
    I18n.with_locale(player.user.notification_locale) do
      {
        title: I18n.t("notifications.turn.title", game: game.name),
        body: I18n.t("notifications.turn.#{turn_kind(game)}"),
        path: Rails.application.routes.url_helpers.game_path(game),
        tag: "game-#{game.id}"
      }
    end
  end

  def turn_kind(game)
    if game.bidding?
      game.bids.none? && game.round_scores.any? ? :new_hand : :bid
    else
      :play
    end
  end
end
