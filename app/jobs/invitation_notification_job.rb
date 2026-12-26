class InvitationNotificationJob < ApplicationJob
  self.enqueue_after_transaction_commit = true

  queue_as :default
  discard_on ActiveJob::DeserializationError

  def perform(invitation)
    return unless PushSubscription.enabled? && invitation.pending? && invitation.game.pending?

    user = invitation.user
    game = invitation.game
    user.push do
      {
        title: I18n.t("notifications.invitation.title", inviter: invitation.inviter.name),
        body: I18n.t("notifications.invitation.body", game: game.name),
        path: Rails.application.routes.url_helpers.join_game_path(game.game_code),
        tag: "game-#{game.id}"
      }
    end
  end
end
