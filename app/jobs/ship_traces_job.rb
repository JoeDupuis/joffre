class ShipTracesJob < ApplicationJob
  self.traced = false
  TOLD_AFTER = 1.hour

  queue_as :default

  def perform
    TraceFile.ship_finished
  rescue TraceBucket::Unavailable => error
    raise if TraceFile.all.first&.started_at&.before?(TOLD_AFTER.ago)

    Rails.logger.warn("Traces wait for the next try: #{error.message}")
  end
end
