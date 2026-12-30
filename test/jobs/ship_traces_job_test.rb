require "test_helper"

class ShipTracesJobTest < ActiveJob::TestCase
  KEYS = { account_id: "account", access_key_id: "id", secret_access_key: "secret" }.freeze

  test "sends finished files and keeps the one still being written" do
    with_traces(**KEYS) do
      write(10.minutes.ago, "old")
      write(Time.current, "new")
      sent = {}
      replacing(TraceBucket, :put, ->(key, body) { sent[key] = key.start_with?("raw/") ? ActiveSupport::Gzip.decompress(body) : body }) { ShipTracesJob.perform_now }
      totals = JSON.parse(sent.delete("totals/daily.json"))
      assert_empty JSON.parse(sent.delete("totals/server.json"))["rows"]
      assert_empty JSON.parse(sent.delete("totals/waits.json"))["rows"].values.flatten

      assert_equal [ "old" ], sent.values
      assert_match %r{\Araw/\d{4}-\d\d-\d\d/\d{4}\.jsonl\.gz\z}, sent.keys.sole
      assert_equal [ "new" ], TraceFile.all.map { |file| file.path.read }
      assert_equal User.humans.count, totals["days"].last.dig("everyone", "accounts")
      assert_equal Time.current.in_time_zone(DailyTotal::TIME_ZONE).to_date.iso8601, totals["days"].last["date"]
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

  test "copies each hand once it is over, with the number shown on the table" do
    game = Game.create!(name: "Copied", players: [ Player.new(user: users(:one), owner: true, dealer: true) ])
    users(:two, :stranger_one, :stranger_two).each { |user| game.players.create!(user:) }
    game.update!(status: :bidding)
    game.place_bid!(player: game.current_bidder, amount: 7)
    3.times { game.place_bid!(player: game.current_bidder, amount: nil) }
    card = game.active_player.playable_cards.first
    game.play_card!(card)

    with_traces do
      ShipTracesJob.perform_now
      assert_empty hands

      31.times { game.play_card!(game.active_player.playable_cards.first) }
      2.times { ShipTracesJob.perform_now }

      hand = hands.sole
      assert_equal [ "#{game.id}-1", "played", 7 ], hand.values_at("table", "status", "contract")
      assert_equal 32, hand["deal"].flatten.uniq.size
      assert_equal (1..36).to_a, hand["moves"].pluck("number")
      assert_equal [ "card", "#{card.suite}-#{card.rank}", card.player.user_id, "person" ], hand["moves"][4].values_at("kind", "value", "user", "actor")
      assert_not_includes hand.to_json, users(:one).name

      game.update!(status: :ended)
      ShipTracesJob.perform_now
      assert_equal [ "played", "unfinished" ], hands.pluck("status")
    end
  end

  test "a hand waits for the next try when it could not be written" do
    hand = PlayedHand.create!(number: 1, status: :passed, dealer: 0, rules: {}, scores: [ 0, 0 ], deal: [])
    ShipTracesJob.perform_now
    assert_nil hand.reload.copied_at

    with_traces { ShipTracesJob.perform_now }
    assert hand.reload.copied_at
  end

  test "files are still sent when hands can't be copied" do
    with_traces(**KEYS) do
      write(10.minutes.ago)
      sent = []
      replacing(PlayedHand, :copy_finished, -> { raise ActiveRecord::StatementTimeout }) do
        replacing(TraceBucket, :put, ->(key, _) { sent << key }) { ShipTracesJob.perform_now }
      end
      assert_equal 1, sent.count { |key| key.start_with?("raw/") }
    end
  end

  test "files are still sent when the day can't be counted" do
    with_traces(**KEYS) do
      write(10.minutes.ago)
      sent = []
      replacing(DailyTotal, :refresh, -> { raise ActiveRecord::StatementTimeout }) do
        replacing(TraceBucket, :put, ->(key, _) { sent << key }) { ShipTracesJob.perform_now }
      end
      assert_equal 1, sent.count { |key| key.start_with?("raw/") }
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

  def hands
    Tracing.directory.glob("*-hands.jsonl").sort.flat_map { |path| path.readlines.map { |line| JSON.parse(line) } }
  end

  def write(time, text = "{}", **options)
    Tracing.directory.join(Tracing::Log.name_at(time, **options)).write(text)
  end
end
