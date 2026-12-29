require "test_helper"

class LineCheckTest < ActiveSupport::TestCase
  test "each check leaves a row, and each minute a summary" do
    server = TCPServer.new("127.0.0.1", 0)
    check = Tracing::LineCheck.new("127.0.0.1", port: server.local_address.ip_port)
    minute = Time.utc(2026, 12, 29, 20, 30)

    with_traces do
      check.check(minute)
      check.check(minute + 5)
      server.close
      check.check(minute + 10)
      assert_empty LineReading.all
      check.check(minute + 60)

      rows = traces("line")
      assert_equal [ nil, nil, "Errno::ECONNREFUSED", "Errno::ECONNREFUSED" ], rows.map { |row| row["error"] }
      assert_operator rows.first["ms"], :>=, 0
      assert_equal "2026-12-29T20:30:10.000Z", rows.third["time"]
      assert_equal [ minute, 3, 1, rows.first(2).pluck("ms").max ], LineReading.sole.values_at(:time, :checks, :lost, :worst_ms)
    end
  end

  test "a summary that can't be saved doesn't stop the checks" do
    check = Tracing::LineCheck.new("127.0.0.1", port: 1)
    minute = Time.utc(2026, 12, 29, 20, 30)

    with_traces do
      check.check(minute)
      replacing(LineReading, :keep, ->(*) { raise ActiveRecord::StatementTimeout }) { check.check(minute + 60) }
      check.check(minute + 120)
      assert_equal 3, traces("line").size
      assert_equal [ minute + 60, 1 ], LineReading.sole.values_at(:time, :checks)
    end
  end

  test "a minute without any answer has no times" do
    LineReading.keep(Time.current, [ nil, nil ])
    assert_equal [ 2, 2, nil, nil ], LineReading.sole.values_at(:checks, :lost, :typical_ms, :worst_ms)
  end

  test "a name that can't be found is a lost check" do
    with_traces do
      Tracing::LineCheck.new("nowhere.invalid").check
      assert_equal "Socket::ResolutionError", traces("line").sole["error"]
    end
  end

  test "summaries go after a month" do
    LineReading.keep(31.days.ago, [ 1 ])
    LineReading.keep(1.day.ago, [ 2 ])
    LineReading.prune
    assert_equal [ 2.0 ], LineReading.pluck(:typical_ms)
  end

  test "nothing starts when traces are off or there is no public address" do
    with_traces(on: false) { assert_nil Tracing::LineCheck.start }
    with_traces { assert_nil Tracing::LineCheck.start }
  end
end
