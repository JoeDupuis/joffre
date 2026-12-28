class TurnNoticeJob < ApplicationJob
  self.enqueue_after_transaction_commit = true

  queue_as :default
  discard_on ActiveJob::DeserializationError

  def perform(player, notice, turn_ends_at = nil)
    game = player.game
    return unless PushSubscription.enabled? && game.in_progress?
    return if player.watching?
    return unless notice.to_sym == :away ? player.away? : game.turn_player == player && game.turn_ends_at == turn_ends_at

    notice = :waiting if game.everyone_away?

    player.user.push do
      {
        title: I18n.t("notifications.#{notice}.title", game: game.name_for(player.user)),
        body: I18n.t("notifications.#{notice}.body", count: Game::REMINDER.in_hours.to_i),
        path: Rails.application.routes.url_helpers.game_path(game),
        tag: "game-#{game.id}"
      }
    end
  end
end
