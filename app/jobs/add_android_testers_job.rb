class AddAndroidTestersJob < ApplicationJob
  SPACING = 10.minutes

  queue_as :default
  limits_concurrency to: 1, key: "android_testers", duration: 5.minutes
  retry_on TesterTask::Unavailable, wait: SPACING, attempts: 3

  def perform
    return unless AndroidTester.open?

    testers = AndroidTester.to_ask.to_a
    return if testers.empty? || !TesterTask.enabled?

    free_at = AndroidTester.maximum(:asked_at)&.+(SPACING)
    return self.class.set(wait_until: free_at).perform_later if free_at&.future?

    TesterTask.start(testers)
    AndroidTester.asked(testers)
  end
end
