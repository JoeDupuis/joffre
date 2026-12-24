class PublicTableAlertJob < ApplicationJob
  self.enqueue_after_transaction_commit = true

  queue_as :default
  discard_on ActiveJob::DeserializationError

  def perform(player, kind, someone)
    game = player.game
    return unless PushSubscription.enabled? && game.pending? && !player.watching?
    return if kind == "proposal" && !(game.asking? && player.bots_answer.nil?)

    user = player.user
    notification = I18n.with_locale(user.notification_locale) do
      {
        title: I18n.t("notifications.public_table.#{kind}.title", name: someone.name),
        body: I18n.t("notifications.public_table.#{kind}.body", game: game.name),
        path: Rails.application.routes.url_helpers.game_path(game),
        tag: "game-#{game.id}"
      }
    end
    user.push(**notification)
  end
end
