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

  test "without a bucket, keeps 30 days on the server" do
    with_traces do
      write(31.days.ago)
      write(29.days.ago)
      ShipTracesJob.perform_now
      assert_equal 1, TraceFile.all.size
    end
  end

  test "signs what it sends and reads the listing" do
    with_traces(**KEYS) do
      asked = []
      listing = "<?xml version='1.0'?><ListBucketResult xmlns='http://s3.amazonaws.com/doc/2006-03-01/'><Contents><Key>raw/2026-12-24/0925.jsonl.gz</Key></Contents></ListBucketResult>"
      answer = Net::HTTPOK.new("1.1", "200", "OK")
      answer.define_singleton_method(:body) { listing }
      http = Object.new
      http.define_singleton_method(:request) { |request| asked << request; answer }
      replacing(Net::HTTP, :start, ->(*, **, &block) { block.call(http) }) do
        TraceBucket.put("raw/2026-12-24/0925.jsonl.gz", "body")
        assert_equal [ "raw/2026-12-24/0925.jsonl.gz" ], TraceBucket.keys("2026-12-24")
      end

      assert_equal [ "/joffre-traces/raw/2026-12-24/0925.jsonl.gz", "/joffre-traces/?list-type=2&prefix=raw%2F2026-12-24%2F" ], asked.map(&:path)
      assert(asked.all? { |request| request["authorization"].start_with?("AWS4-HMAC-SHA256 Credential=id/") })
      assert_includes TraceBucket.link("raw/2026-12-24/0925.jsonl.gz"), "X-Amz-Signature="
    end
  end

  private

  def write(time, text = "{}")
    Tracing.directory.join(Tracing::Log.name_at(time)).write(text)
  end
end
