require "test_helper"

class TripTest < ActiveSupport::TestCase
  ID = "11111111-1111-4111-8111-111111111111"
  FORM = "22222222-2222-4222-8222-222222222222"
  TURBO = "33333333-3333-4333-8333-333333333333"

  test "splits a request into steps that add up to what the player waited" do
    take(server, phone)

    assert_equal [ 1, 300.0 ], totals.values_at("requests", "total")
    assert_equal({ "form_way" => 0, "form_server" => 0, "connect" => 10, "player" => 40, "cloudflare" => 5, "line" => 95, "front" => 10, "queries" => 8, "page" => 25, "rest" => 7, "back" => 90, "download" => 10 }, totals.slice(*Trip::STEPS))
    assert_equal totals["total"], totals.slice(*Trip::STEPS).values.sum
  end

  test "nested views count once, without their queries" do
    spans = [ { name: "sql", at: 1, ms: 2 }, { name: "partial", at: 6, ms: 4 }, { name: "sql", at: 7, ms: 3 }, { name: "view", at: 5, ms: 20 }, { name: "view", at: 30, ms: 1 } ]
    take(server(sql_ms: 5, spans:), phone)
    assert_equal [ 5, 18, 17 ], totals.values_at("queries", "page", "rest")
  end

  test "waits for a browser row that arrives in a later file, and counts it once" do
    take(server)
    assert_empty TripDay.all
    2.times { take(server, phone) }
    take(phone)
    assert_equal 1, totals["requests"]
  end

  test "a form is split from the page it led to" do
    take(server(id: FORM, status: 303, turbo: TURBO, front_ms: 5, ms: 30), server(turbo: TURBO), phone(redirect_ms: 100))
    assert_equal [ 65, 35, 400 ], totals.values_at("form_way", "form_server", "total")
  end

  test "a page that didn't change is not a form, and every redirect on the way counts" do
    other = "44444444-4444-4444-8444-444444444444"
    take(server(id: FORM, status: 303, turbo: TURBO, front_ms: 5, ms: 30), server(id: other, status: 302, turbo: TURBO, front_ms: 1, ms: 4), server(status: 304, turbo: TURBO), phone(redirect_ms: 100))
    assert_equal [ 60, 40, 400 ], totals.values_at("form_way", "form_server", "total")
  end

  test "a page load counts until its answer is in, not until its pictures are" do
    take(server, phone(name: "page", ms: 1500))
    assert_equal 300, totals["total"]
  end

  test "views are still known when a request has too many queries to list" do
    take(server(spans: [], spans_dropped: 40, view_ms: 25), phone)
    assert_equal 25, totals["page"]
  end

  test "clocks that disagree never make a step negative" do
    take(server(line_ms: 2), phone)
    assert_equal [ 0, 185 ], totals.values_at("line", "back")

    TripDay.delete_all
    Trip.delete_all
    take(server(line_ms: 193), phone)
    assert_equal [ 185, 0 ], totals.values_at("line", "back")
  end

  test "leaves out what nobody waits for, and rows that can't be split" do
    take(server(name: "Games::SightingsController#create"), phone)
    take(server(prefetch: true), phone)
    take(server(line_ms: nil), phone)
    take(server(time: 3.days.ago.utc.iso8601(3)), phone)
    assert_empty Trip.all

    take(server(name: nil), server(id: FORM, time: "soon"), phone(id: FORM))
    assert_empty Trip.all

    take(server, phone(edge_ms: nil), "{\"kind\":\"request\",")
    assert_empty TripDay.all
  end

  test "adds requests to the bucket of their time, on the day in Vancouver" do
    ids = Array.new(3) { SecureRandom.uuid }
    travel_to Time.utc(2026, 12, 30, 12) do
      times = [ "2026-12-30T06:59:00.000Z", "2026-12-30T07:01:00.000Z", "2026-12-30T07:02:00.000Z" ]
      take(*ids.zip(times).map { |id, time| server(id:, time:) }, *ids.zip([ 300, 300, 5000 ]).map { |id, ms| phone(id:, wait_ms: ms - 20) })
      assert_equal [ [ "2026-12-29", 1 ], [ "2026-12-30", 2 ] ], TripDay.order(:date).map { |day| [ day.date.iso8601, day.rows.size ] }

      sent = {}
      replacing(TraceBucket, :put, ->(key, body) { sent[key] = JSON.parse(body) }) { TripDay.publish }
      file = sent.fetch("totals/trips.json")
      assert_equal TripDay::COLUMNS, file["columns"]
      assert_equal [ TripDay.bucket_of(300), 1, 300.0 ], file.dig("days", 1, "rows", 0).first(3)

      travel 3.days
      Trip.prune
      assert_empty Trip.all
      assert_equal 2, TripDay.count
    end
  end

  test "a file is counted once it is sent" do
    with_traces(account_id: "account", access_key_id: "id", secret_access_key: "secret") do
      write = ->(rows, part) { Tracing.directory.join(Tracing::Log.name_at(10.minutes.ago, part:)).write(rows.join("\n")) }
      write.call([ server, phone ], nil)
      write.call([ server(id: FORM), phone(id: FORM) ], "visitors")
      replacing(TraceBucket, :put, ->(*) { raise TraceBucket::Unavailable, "down" }) { ShipTracesJob.perform_now }
      assert_empty TripDay.all

      replacing(TraceBucket, :put, ->(*) { }) do
        replacing(Trip, :take, ->(*) { raise ActiveRecord::StatementTimeout }) { ShipTracesJob.perform_now }
        assert_equal 1, TraceFile.all.size
        ShipTracesJob.perform_now
      end
      assert_equal 1, totals["requests"]
      assert_empty TraceFile.all
    end
  end

  private

  def take(*rows)
    Tempfile.create do |file|
      file.write(rows.join("\n"))
      file.close
      Trip.take(Pathname(file.path))
    end
  end

  def totals
    TripDay::COLUMNS.zip(TripDay.sole.rows.sole).to_h
  end

  def server(**changes)
    spans = [ { name: "sql", at: 1, ms: 8 }, { name: "view", at: 10, ms: 25 } ]
    { time: Time.current.utc.iso8601(3), release: "abc", kind: "request", name: "Games::MovesController#index", id: ID, ms: 40, status: 200, sql_ms: 8, line_ms: 100, front_ms: 10, spans:, **changes }.compact.to_json
  end

  def phone(**changes)
    { time: Time.current.utc.iso8601(3), release: "abc", kind: "browser", name: "request", id: ID, ms: 300, wait_ms: 280, connect_ms: 10, download_ms: 10, edge_ms: 5, origin_ms: 235, **changes }.compact.to_json
  end
end
