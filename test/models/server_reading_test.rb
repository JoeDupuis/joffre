require "test_helper"

class ServerReadingTest < ActiveSupport::TestCase
  test "keeps what changed since the reading before" do
    now = Time.current.change(usec: 0)
    take(at: now, cpu: "100 0 50 800 50 0 0 0", writes: 10, write_ms: 100, stuck: 1_000_000)
    assert_nil ServerReading.sole.cpu
    assert_equal 60, ServerReading.sole.memory

    take(at: now + 1.minute, cpu: "120 0 60 860 60 0 0 0", writes: 14, write_ms: 120, stuck: 3_500_000)
    assert_equal [ 30.0, 5.0, 2500.0 ], latest
  end

  test "a late reading counts per minute, and no finished write means no wait is known" do
    now = Time.current.change(usec: 0)
    take(at: now, cpu: "100 0 50 800 50 0 0 0", writes: 10, write_ms: 100, stuck: 1_000_000)
    take(at: now + 5.minutes, cpu: "120 0 60 860 60 0 0 0", writes: 10, write_ms: 100, stuck: 11_000_000)
    assert_equal [ 30.0, nil, 2000.0 ], latest
  end

  test "leaves out the change after a restart or a long gap" do
    now = Time.current.change(usec: 0)
    take(at: now, cpu: "100 0 50 800 50 0 0 0", writes: 10, write_ms: 100, stuck: 1_000_000)
    take(at: now + 1.minute, cpu: "1 0 1 8 1 0 0 0", writes: 1, write_ms: 1, stuck: 10)
    assert_equal [ nil, nil, nil ], latest

    take(at: now + 1.hour, cpu: "120 0 60 860 60 0 0 0", writes: 14, write_ms: 120, stuck: 3_500_000)
    assert_equal [ nil, nil, nil ], latest
  end

  test "works where the server can't be read" do
    machine = Machine.new(root: "/nowhere", storage: "/nowhere")
    replacing(Machine, :new, -> { machine }) { ServerReading.take }
    assert_equal({}, ServerReading.sole.counters)
    assert_nil ServerReading.sole.memory
  end

  test "publishes averages and worst minutes every 15 minutes" do
    start = Time.utc(2026, 12, 29, 20)
    travel_to(start + 20.minutes) do
      ServerReading.create!(time: start + 1.minute, cpu: 2, drive_wait_ms: 3)
      ServerReading.create!(time: start + 2.minutes, cpu: 4, drive_wait_ms: 700)
      ServerReading.create!(time: start + 15.minutes, cpu: 5)
      ServerReading.create!(time: start - 31.days, cpu: 50)
      LineReading.keep(start + 1.minute, [ 2.0, 3.0, 9.0 ])
      LineReading.keep(start + 2.minutes, [ nil, nil ])
      LineReading.keep(start + 15.minutes, [ nil ])
      LineReading.keep(start - 31.days, [ 1.0 ])
      sent = {}
      replacing(TraceBucket, :put, ->(key, body) { sent[key] = JSON.parse(body) }) { ServerReading.publish }

      file = sent.fetch("totals/server.json")
      rows = file["rows"].map { |row| file["columns"].zip(row).to_h }
      assert_equal [ start.to_i, (start + 15.minutes).to_i ], rows.pluck("time")
      assert_equal [ 3.0, 4.0, 351.5, 700.0, nil ], rows.first.values_at("cpu", "cpu_worst", "drive_wait_ms", "drive_wait_ms_worst", "memory")

      assert_equal %w[ time typical_ms worst_ms checks lost ], file.dig("line", "columns")
      assert_equal [ [ start.to_i, 3.0, 9.0, 5, 2 ], [ (start + 15.minutes).to_i, nil, nil, 1, 1 ] ], file.dig("line", "rows")

      ServerReading.prune
      assert_equal 3, ServerReading.count
    end
  end

  private

  def take(at:, cpu:, writes:, write_ms:, stuck:)
    Dir.mktmpdir do |root|
      drive = Rails.root.stat
      Dir.mkdir("#{root}/pressure")
      File.write("#{root}/stat", "cpu  #{cpu} 0 0\ncpu0 1 1 1 1 1 1 1 1 0 0\n")
      File.write("#{root}/meminfo", "MemTotal:       1000 kB\nMemFree:          100 kB\nMemAvailable:    400 kB\n")
      File.write("#{root}/diskstats", " 999 9 other 1 1 1 1 1 1 1 1 1 1 1\n #{drive.dev_major} #{drive.dev_minor} disk 1 1 1 1 #{writes} 1 1 #{write_ms} 1 1 1\n")
      File.write("#{root}/pressure/io", "some avg10=0.00 avg60=0.00 avg300=0.00 total=#{stuck}\nfull avg10=0.00 avg60=0.00 avg300=0.00 total=1\n")
      machine = Machine.new(root:, storage: Rails.root)
      travel_to(at) { replacing(Machine, :new, -> { machine }) { ServerReading.take } }
    end
  end

  def latest
    ServerReading.order(:time).last.values_at(:cpu, :drive_wait_ms, :drive_stuck_ms).map { |value| value&.round(3) }
  end
end
