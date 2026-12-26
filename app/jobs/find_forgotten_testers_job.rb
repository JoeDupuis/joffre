class FindForgottenTestersJob < ApplicationJob
  class StillWaiting < StandardError; end

  queue_as :default

  def perform
    AddAndroidTestersJob.perform_later
    return unless AndroidTester.open? && TesterTask.enabled?

    count = AndroidTester.forgotten.count
    Rails.error.report(StillWaiting.new("#{count} Android testers have waited more than a day"), handled: true) if count.positive?
  end
end
