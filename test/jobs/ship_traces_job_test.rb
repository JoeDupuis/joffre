require "test_helper"

class ShipTracesJobTest < ActiveJob::TestCase
  KEYS = { account_id: "account", access_key_id: "id", secret_access_key: "secret" }.freeze

  test "sends finished files and keeps the one still being written" do
    with_traces(**KEYS) do
      write(10.minutes.ago, "old")
      write(Time.current, "new")
      sent = {}
      replacing(TraceBucket, :put, ->(key, body) { sent[key] = ActiveSupport::Gzip.decompress(body) }) { ShipTracesJob.perform_now }

      assert_equal [ "old" ], sent.values
      assert_match %r{\Araw/\d{4}-\d\d-\d\d/\d{4}\.jsonl\.gz\z}, sent.keys.sole
      assert_equal [ "new" ], TraceFile.all.map { |file| file.path.read }
    end
  end

  test "keeps files when the bucket does not answer, and tells after an hour" do
    with_traces(**KEYS) do
      write(10.minutes.ago)
      refuse = ->(*) { raise TraceBucket::Unavailable, "down" }
      replacing(TraceBucket, :put, refuse) do
        ShipTracesJob.perform_now
        write(2.hours.ago)
        assert_raises(TraceBucket::Unavailable) { ShipTracesJob.perform_now }
      end
      assert_equal 2, TraceFile.all.size
    end
  end

  test "works through a backlog a part at a time" do
    with_traces(**KEYS) do
      (TraceFile::SENT_AT_ONCE + 1).times { |number| write((10 + number * 5).minutes.ago) }
      replacing(TraceBucket, :put, ->(*) { }) { ShipTracesJob.perform_now }
      assert_equal 1, TraceFile.all.size
    end
  end

  test "without a bucket, keeps 30 days on the server" do
    with_traces do
      write(31.days.ago)
      write(29.days.ago)
      ShipTracesJob.perform_now
      assert_equal 1, TraceFile.all.size
    end
  end

  test "drops the oldest files when there are too many" do
    with_traces do
      write(20.minutes.ago, "old")
      write(10.minutes.ago, "new")
      files = TraceFile.all.each { |file| file.define_singleton_method(:size) { 300.megabytes } }
      replacing(TraceFile, :all, -> { files }) { TraceFile.prune }
      assert_equal [ "new" ], TraceFile.all.map { |file| file.path.read }
    end
  end

  test "visitors' files never push out the others" do
    with_traces(**KEYS) do
      write(20.minutes.ago, "server")
      write(10.minutes.ago, "older visitor", part: "visitors")
      write(5.minutes.ago, "visitor", part: "visitors")
      files = TraceFile.all.each { |file| file.define_singleton_method(:size) { 60.megabytes } }
      replacing(TraceFile, :all, -> { files }) { TraceFile.prune }
      assert_equal %w[ server visitor ], TraceFile.all.map { |file| file.path.read }
      assert_match(/\/\d{4}-visitors\.jsonl\.gz\z/, TraceFile.all.last.key)
    end
  end

  test "signs what it sends" do
    with_traces(**KEYS) do
      asked = []
      http = Object.new
      http.define_singleton_method(:request) { |request| asked << request; Net::HTTPOK.new("1.1", "200", "OK") }
      replacing(Net::HTTP, :start, ->(*, **, &block) { block.call(http) }) { TraceBucket.put("raw/2026-12-24/0925.jsonl.gz", "body") }

      request = asked.sole
      assert_equal [ "PUT", "/joffre-traces/raw/2026-12-24/0925.jsonl.gz", "body" ], [ request.method, request.path, request.body ]
      assert request["authorization"].start_with?("AWS4-HMAC-SHA256 Credential=id/")
    end
  end

  test "says so when the bucket refuses" do
    with_traces(**KEYS) do
      replacing(Net::HTTP, :start, ->(*, **) { Net::HTTPForbidden.new("1.1", "403", "Forbidden") }) do
        assert_raises(TraceBucket::Unavailable) { TraceBucket.put("key", "body") }
      end
    end
  end

  private

  def write(time, text = "{}", **options)
    Tracing.directory.join(Tracing::Log.name_at(time, **options)).write(text)
  end
end
