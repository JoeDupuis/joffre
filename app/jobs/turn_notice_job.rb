class TurnNoticeJob < ApplicationJob
  self.enqueue_after_transaction_commit = true

  queue_as :default
  discard_on ActiveJob::DeserializationError

  def perform(player, notice, turn = nil)
    game = player.game
    return unless PushSubscription.enabled? && game.in_progress?
    return if player.watching?
    return unless notice.to_sym == :away ? player.away? : game.turn_player == player && game.turn_key == turn && !player.away?

    I18n.with_locale(player.user.notification_locale) do
      player.user.push(
        title: I18n.t("notifications.#{notice}.title", game: game.name),
        body: I18n.t("notifications.#{notice}.body", count: Game::REMINDER.in_hours.to_i),
        path: Rails.application.routes.url_helpers.game_path(game),
        tag: "game-#{game.id}"
      )
    end
  end
end
