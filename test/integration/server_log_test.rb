require "test_helper"

class ServerLogTest < ActionDispatch::IntegrationTest
  class BrokenJob < ApplicationJob
    def perform(*)
      raise ArgumentError, "bad \"typed\nwords\" from joe@example.com"
    end
  end

  setup do
    @game = games(:playing_game)
    @user = players(:playing_game_player_one).user
    @output = StringIO.new
    @logger = ActiveSupport::TaggedLogging.logger(@output, level: :info).extend(Tracing::ServerLog)
    @others = Rails.logger.broadcasts.dup
    @others.each { |logger| Rails.logger.stop_broadcasting_to(logger) }
    Rails.logger.broadcast_to(@logger)
  end

  teardown do
    Rails.logger.stop_broadcasting_to(@logger)
    Rails.logger.broadcast_to(*@others)
  end

  test "a request can be read back, without what the player typed" do
    sign_in_as(@user)
    with_traces do
      post game_messages_url(@game), params: { message: { body: "secret plan" } }, headers: { "REMOTE_ADDR" => "203.0.113.9" }

      text = kept.map { |row| row["text"] }
      assert_includes text, "Started POST /games/#{@game.id}/messages"
      assert_includes text, "Processing by Games::MessagesController#create as HTML"
      assert_includes text, %(Parameters: {"message"=>{"body"=>"[hidden]"}, "game_id"=>"#{@game.id}"})
      assert text.any? { |line| line.match?(/\ACompleted \d{3} [\w ]+ in \d+ms/) }
      [ "secret plan", "203.0.113.9" ].each { |private| assert_not_includes kept.to_json, private }
      assert_includes @output.string, "secret plan"
    end
  end

  test "emails, codes, tokens and addresses stay out" do
    with_traces do
      post session_url, params: { email_address: "someone@example.com", password: "hunter22" }
      get "/passwords/abcdefghij1234567890klmn/edit"
      get "/join/ABCD1234?name=%22Alice+B%22"
      get "/nowhere/someone@example.com/Alice"
      [ "code 482913 for someone@example.com", "from 2001:db8::ff00:42:8329 and 203.0.113.9", "unexpected token at 'my words'" ].each { |line| Rails.logger.warn(line) }

      text = kept.to_json
      [ "someone@example.com", "hunter22", "abcdefghij1234567890klmn", "ABCD1234", "Alice", "482913", "2001:db8", "203.0.113.9", "my words" ].each { |private| assert_not_includes text, private }
    end
  end

  test "a crash keeps its place, its request and its lines" do
    with_traces do
      message = "ActionView::Template::Error (undefined method 'hand' for nil):\n    12: <p>\"Bonjour\"</p>\n\napp/models/game.rb:12:in `hand'\n/usr/local/bundle/ruby/3.3.0/gems/rack-3.2.9/lib/rack.rb:1234:in `block in call'"
      id = SecureRandom.uuid
      Rails.logger.tagged(id) { Rails.logger.fatal(message) }

      row = kept.sole
      assert_equal [ "fatal", id ], row.values_at("level", "id")
      assert_equal [ "app/models/game.rb:12:in `hand'", "/usr/local/bundle/ruby/3.3.0/gems/rack-3.2.9/lib/rack.rb:1234:in `block in call'" ], row["text"].lines(chomp: true).last(2)
      assert_not_includes row["text"], "Bonjour"
      assert row["text"].start_with?("ActionView::Template::Error (undefined method")
    end
  end

  test "an error handed to the logger keeps its kind" do
    with_traces do
      Rails.logger.error(RuntimeError.new("lost the hand"))
      assert_equal "RuntimeError (lost the hand)", kept.sole["text"]
    end
  end

  test "a failed job can be followed without its words" do
    with_traces do
      job = BrokenJob.new("typed words", @user)
      assert_raises(ArgumentError) { job.perform_now }

      started, failed = kept
      assert_equal job.job_id, started["id"]
      assert_includes started["text"], "(Job ID: #{job.job_id})"
      assert_includes failed["text"], "ArgumentError (bad [hidden]"
      assert_match(/in [\d.]+ms/, failed["text"])
      assert_no_match(/typed|words|joe@/, kept.to_json)
    end
  end

  test "odd bytes never stop a log line" do
    with_traces do
      Rails.logger.info("bad \xFF byte")
      assert_equal "bad \u{FFFD} byte", kept.sole["text"]
    end
  end

  test "numbers someone sends are hidden unless they name a record" do
    lines = { %({"message"=>{"body"=>"1234"}, "n"=>482913, "game_id"=>"12", "ids"=>[1, 2]}) => %({"message"=>{"body"=>"[hidden]"}, "n"=>[hidden], "game_id"=>"12", "ids"=>[[hidden], [hidden]]}),
      %({"id" => 12, "x" => -1.5e3, "note" => "a \\" => 1", "typed words"=>"1"}) => %({"id" => 12, "x" => [hidden], "note" => "[hidden]", "[hidden]"=>"[hidden]"}) }
    lines.each { |given, wanted| assert_equal "Parameters: #{wanted}", Tracing::ServerLog.clean("  Parameters: #{given}") }
  end

  test "two loggers and a full disk don't chase each other" do
    second = ActiveSupport::TaggedLogging.logger(StringIO.new).extend(Tracing::ServerLog)
    Rails.logger.broadcast_to(second)
    with_traces do
      replacing(Tracing::Log, :append, ->(*, **) { raise Errno::ENOSPC }) { assert_nothing_raised { Rails.logger.warn("still here") } }
    end
  ensure
    Rails.logger.stop_broadcasting_to(second)
  end

  test "quieter lines are skipped and a full disk never stops the app" do
    with_traces do
      Rails.logger.debug { "too quiet" }
      @logger.debug { "too quiet" }
      assert_empty kept

      replacing(Tracing::Log, :append, ->(*, **) { raise Errno::ENOSPC }) { Rails.logger.warn("still here") }
      assert_includes @output.string, "still here"
      assert_includes @output.string, "Could not trace: Errno::ENOSPC"
    end
  end

  test "a block is run once" do
    with_traces do
      runs = 0
      @logger.info { runs += 1; "from a block" }
      assert_equal [ 1, "from a block" ], [ runs, kept.sole["text"] ]
    end
  end

  private

  def kept
    Tracing.directory.glob("*-logs.jsonl").sort.flat_map { |path| path.readlines.map { |line| JSON.parse(line) } }
  end
end
