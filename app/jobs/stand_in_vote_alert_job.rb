class StandInVoteAlertJob < ApplicationJob
  self.enqueue_after_transaction_commit = true

  queue_as :default
  discard_on ActiveJob::DeserializationError

  def perform(player, voter, missing)
    game = player.game
    return unless PushSubscription.enabled?
    return if player.watching? || player.voted_for_stand_in? || !voter.voted_for_stand_in? || game.missing_player != missing

    player.user.push do
      {
        title: I18n.t("notifications.stand_in_vote.title", game: game.name_for(player.user)),
        body: I18n.t("notifications.stand_in_vote.body", voter: voter.user.name, name: missing.user.name),
        path: Rails.application.routes.url_helpers.game_path(game),
        tag: "game-#{game.id}"
      }
    end
  end
end
