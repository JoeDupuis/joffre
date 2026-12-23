class ErrorNotificationJob < ApplicationJob
  queue_as :default
  discard_on ActiveJob::DeserializationError

  def perform(error_report)
    error_report.notify_admins if PushSubscription.enabled?
  end
end
