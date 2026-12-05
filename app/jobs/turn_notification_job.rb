class TurnNotificationJob < ApplicationJob
  self.enqueue_after_transaction_commit = true

  queue_as :default
  discard_on ActiveJob::DeserializationError

  def perform(player)
    game = player.game
    return unless PushSubscription.enabled?
    return unless game.turn_player == player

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
