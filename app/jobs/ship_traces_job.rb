class ShipTracesJob < ApplicationJob
  self.traced = false
  TOLD_AFTER = 1.hour

  queue_as :default
  limits_concurrency to: 1, key: "traces", duration: 15.minutes, on_conflict: :discard

  def perform
    Rails.error.handle { PlayedHand.copy_finished }
    Rails.error.handle { DailyTotal.refresh }
    TraceFile.ship_finished
    return unless TraceBucket.enabled?

    Rails.error.handle { DailyTotal.publish }
    Rails.error.handle { ServerReading.publish }
    Rails.error.handle { TripSlot.publish }
  rescue TraceBucket::Unavailable => error
    raise if TraceFile.all.first&.started_at&.before?(TOLD_AFTER.ago)

    Rails.logger.warn("Traces wait for the next try: #{error.message}")
  end
end
