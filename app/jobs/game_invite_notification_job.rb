class GameInviteNotificationJob < ApplicationJob
  self.enqueue_after_transaction_commit = true

  queue_as :default
  discard_on ActiveJob::DeserializationError

  def perform(player)
    return unless PushSubscription.enabled?

    game = player.game
    owner = game.owner
    return unless game.pending? && owner

    user = player.user
    notification = I18n.with_locale(user.notification_locale) do
      {
        title: I18n.t("notifications.invite.title", game: game.name),
        body: I18n.t("notifications.invite.body", owner: owner.name),
        path: Rails.application.routes.url_helpers.game_path(game),
        tag: "game-#{game.id}"
      }
    end
    user.push(**notification)
  end
end
