require "test_helper"

class ErrorReportTest < ActiveSupport::TestCase
  include ActionMailer::TestHelper

  test "groups repeats of the same error without an alert" do
    assert_no_enqueued_jobs(only: ErrorNotificationJob) do
      assert_difference("ErrorReport.count", 1) { 3.times { ErrorReport.record(failure) } }
    end

    report = ErrorReport.last
    assert_equal 3, report.occurrences
    assert_equal "RuntimeError", report.error_class
    assert_equal "boom", report.message
  end

  test "alerts once a day when an error hits several players within an hour" do
    players = [ users(:one), users(:two), users(:no_friends) ]
    assert_no_enqueued_jobs(only: ErrorNotificationJob) { players.first(2).each { |user| ErrorReport.record(failure, user:) } }
    assert_enqueued_jobs(1, only: ErrorNotificationJob) { players.each { |user| ErrorReport.record(failure, user:) } }

    travel 2.days do
      assert_no_enqueued_jobs(only: ErrorNotificationJob) { ErrorReport.record(failure, user: users(:one)) }
      assert_enqueued_jobs(1, only: ErrorNotificationJob) { players.each { |user| ErrorReport.record(failure, user:) } }
    end
  end

  test "alerts when an error keeps repeating within an hour, but not for visitors" do
    assert_no_enqueued_jobs(only: ErrorNotificationJob) { 9.times { ErrorReport.record(failure) } }
    assert_enqueued_jobs(1, only: ErrorNotificationJob) { ErrorReport.record(failure) }
    assert_no_enqueued_jobs(only: ErrorNotificationJob) { 12.times { ErrorReport.record_from_browser(name: "Bot") } }
  end

  test "every message from a player is an alert" do
    assert_enqueued_jobs(4, only: ErrorNotificationJob) { %i[feedback idea].each { |kind| 2.times { ErrorReport.record_message(kind, "Help", user: users(:one)) } } }
  end

  test "emails an error or an idea only when push reaches no device, and always emails a problem" do
    users(:one).update!(admin: true)
    report = ErrorReport.record(failure)
    feedback = ErrorReport.record_message(:feedback, "Help", user: users(:two))
    idea = ErrorReport.record_message(:idea, "Bigger cards", user: users(:two))

    with_vapid_keys do
      capture_web_pushes do
        assert_no_enqueued_emails { [ report, idea ].each(&:notify_admins) }
        assert_enqueued_emails(1) { feedback.notify_admins }
      end
    end

    with_vapid_keys do
      expired = Struct.new(:body, :code).new("gone", "410")
      failing = ->(**) { raise WebPush::ExpiredSubscription.new(expired, "push.test") }
      original = WebPush.method(:payload_send)
      WebPush.define_singleton_method(:payload_send, failing)
      assert_enqueued_emails(2) { [ report, idea ].each(&:notify_admins) }
    ensure
      WebPush.define_singleton_method(:payload_send, original)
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

  test "a flood of serious errors stops at three alerts an hour" do
    assert_enqueued_jobs(3, only: ErrorNotificationJob) do
      ("a".."e").each { |letter| 10.times { ErrorReport.record_from_browser(name: "Error#{letter}", user: users(:two)) } }
    end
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

  test "every error is copied for the bucket, and again once the browser adds its steps" do
    with_traces do
      user = users(:one)
      ErrorReport.record(failure, source: "GamesController#show", user:, page: "GET /games/12", request_id: "abc")
      ErrorReport.record_from_browser(name: "Request answered 500", request_id: "abc", user:, screen: "400x800", steps: [ [ 3, "tap button.slot in form /games/12/plays" ], [ 1, "POST /games/12/plays 500 in 1234 ms" ] ])

      first, second = copies
      assert_equal [ "server", "RuntimeError", "boom", "GamesController#show", user.id, "GET /games/12", "abc" ], first.values_at("kind", "name", "message", "source", "user", "page", "id")
      assert_match(/error_report_test\.rb:\d+/, first["backtrace"].first)
      assert_equal first["event"], second["event"]
      assert_equal [ [ 3, "tap button.slot in form /games/12/plays" ], [ 1, "POST /games/12/plays 500 in 1234 ms" ] ], second["steps"].map(&:values)
    end
  end

  test "copies for the bucket leave out typed text, names, emails and codes" do
    with_traces do
      ErrorReport.record_message(:feedback, "Bob keeps cheating", user: users(:one), page: "/games/12")
      ErrorReport.record_message(:idea, "Let Bob play twice", user: users(:one))
      ErrorReport.record_from_browser(name: "SyntaxError", message: %(Unexpected "Bob said hi" from bob@example.com code 482913), stack: "SyntaxError: Unexpected \"Bob said hi\"\n    at read (https://joffre.test/assets/controllers/chat_controller-0a1b2c3d.js:12:34)", page: "/join/ABCD1234")

      feedback, idea, error = copies
      assert_equal [ "feedback", "[hidden]", users(:one).id ], feedback.values_at("kind", "message", "user")
      assert_equal [ "idea", "[hidden]" ], idea.values_at("kind", "message")
      assert_equal [ "SyntaxError: Unexpected [hidden]", "at read (controllers/chat_controller.js:12:34)" ], error["backtrace"]
      assert_no_match(/Bob|bob@|482913|ABCD1234|#{users(:one).name}/, copies.to_json)
    end
  end

  test "copies for the bucket say which hand and card a comment is about" do
    with_traces do
      ErrorReport.record_message(:feedback, "Wrong card", user: users(:one), screen_code: ScreenCode.write(312, 3, 21))
      ErrorReport.record_message(:idea, "Bigger cards", user: users(:one))

      feedback, idea = copies
      assert_equal [ "HZRRRB", "312-3", 21, "[hidden]" ], feedback.values_at("screen_code", "table", "move", "message")
      assert_empty idea.slice("screen_code", "table", "move")
    end
  end

  private

  def copies
    Tracing.directory.glob("*-errors.jsonl").sort.flat_map { |path| path.readlines.map { |line| JSON.parse(line) } }
  end

  def failure
    raise "boom"
  rescue => error
    error
  end
end
