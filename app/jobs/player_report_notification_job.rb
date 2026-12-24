class PlayerReportNotificationJob < ApplicationJob
  queue_as :default
  discard_on ActiveJob::DeserializationError

  def perform(player_report)
    player_report.notify_admins
  end
end
