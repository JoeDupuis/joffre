require "test_helper"

class ErrorReportTest < ActiveSupport::TestCase
  include ActionMailer::TestHelper

  test "groups repeats of the same error and alerts once" do
    assert_enqueued_jobs(1, only: ErrorNotificationJob) do
      assert_difference("ErrorReport.count", 1) { 3.times { ErrorReport.record(failure) } }
    end

    report = ErrorReport.last
    assert_equal 3, report.occurrences
    assert_equal "RuntimeError", report.error_class
    assert_equal "boom", report.message
  end

  test "alerts again when an error comes back later" do
    ErrorReport.record(failure)

    travel 2.days do
      assert_enqueued_with(job: ErrorNotificationJob) { ErrorReport.record(failure) }
    end
  end

  test "ignores errors that are normal responses" do
    assert_no_difference("ErrorReport.count") { ErrorReport.record(ActiveRecord::RecordNotFound.new("no")) }
  end

  test "records the same errors when a job raises them" do
    ErrorReportSubscriber.new.report(ActiveRecord::RecordNotFound.new("no"), handled: false, severity: :error, context: { job: NightlyMaintenanceJob.new })

    assert_equal "NightlyMaintenanceJob", ErrorReport.last.source
  end

  test "records failed saves" do
    assert_difference("ErrorReport.count", 1) { ErrorReport.record(ActiveRecord::RecordInvalid.new) }
  end

  test "records messages with broken characters" do
    report = ErrorReport.record(RuntimeError.new("bad \xFF".b))

    assert_equal "bad \u{FFFD}", report.message
  end

  test "the subscriber never raises" do
    ErrorReportSubscriber.new.report(Object.new, handled: false, severity: :error, context: {})

    assert_equal 0, ErrorReport.count
  end

  test "prune drops old reports" do
    old = ErrorReport.record(failure)
    old.update!(last_occurred_at: 31.days.ago)

    ErrorReport.prune

    assert_not ErrorReport.exists?(old.id)
  end

  test "only admins are alerted" do
    users(:one).update!(admin: true)
    report = ErrorReport.record(failure)

    pushes = capture_web_pushes { with_vapid_keys { ErrorNotificationJob.perform_now(report) } }

    assert_equal users(:one).push_subscriptions.pluck(:endpoint).sort, pushes.map { |push| push[:endpoint] }.sort
    assert_not_empty pushes
  end

  test "a flood becomes one grouped alert, and visitors never use up the alerts for players" do
    users(:one).update!(admin: true)
    names = ("a".."m").map { |letter| "Error#{letter}" }
    assert_enqueued_jobs(3, only: ErrorNotificationJob) { names.each { |name| ErrorReport.record_from_browser(name:) } }
    assert_enqueued_jobs(10, only: ErrorNotificationJob) { names.each { |name| ErrorReport.record_from_browser(name:, user: users(:two)) } }

    assert_enqueued_emails(1) { 2.times { ErrorDigestJob.perform_now } }
    assert_nil ErrorReport.find_by(alerted_at: nil)
  end

  test "keeps only the newest events" do
    55.times { ErrorReport.record_from_browser(name: "Again") }
    assert_equal 50, ErrorReport.last.events.count
    assert_equal 55, ErrorReport.last.occurrences
  end

  test "outlives the player and the game" do
    report = ErrorReport.record_from_browser(name: "Gone", user: users(:no_friends))
    users(:no_friends).destroy!
    assert_nil report.latest_event.user
  end

  private

  def failure
    raise "boom"
  rescue => error
    error
  end
end
