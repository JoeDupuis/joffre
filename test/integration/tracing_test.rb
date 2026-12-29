require "test_helper"

class TracingTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  AGENT = "Mozilla/5.0 (Linux; Android 16; Pixel 9) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/158.0.0.0 Mobile Safari/537.36"

  setup do
    @game = games(:playing_game)
    @user = players(:playing_game_player_one).user
    sign_in_as(@user)
  end

  test "a page leaves one row with who, where and what it did" do
    with_traces do
      get game_url(@game), headers: { "User-Agent" => AGENT }

      row = traces.sole
      assert_equal [ "request", "GamesController#show", 200, "GET", "/games/:id", @game.id, @user.id, "Android, Chrome 158" ],
        row.values_at("kind", "name", "status", "method", "path", "game", "user", "device")
      assert_equal row["spans"].count { |span| span["name"] == "sql" }, row["sql_count"]
      assert_includes row["spans"].map { |span| span["detail"] }, "games/show.html.erb"
      assert_operator row["ms"], :>=, row["sql_ms"]
      assert_includes response.headers["server-timing"], %(trace;desc="#{row["id"]}")
      assert_equal response.headers["x-request-id"], row["id"]
    end
  end

  test "typed text, emails and tokens stay out" do
    with_traces do
      post game_messages_url(@game), params: { message: { body: "secret plan" } }
      Message.where("body = 'secret plan'").to_a
      post session_url, params: { email_address: "someone@example.com", password: "hunter22" }
      get "/passwords/abcdefghij1234567890klmn/edit"
      get "/join/ABCD1234"
      get "/nowhere/someone@example.com?token=secret"

      text = traces.to_json
      assert_equal 5, traces("request").size
      [ "secret plan", "someone@example.com", "hunter22", "abcdefghij1234567890klmn", "ABCD1234", "token=" ].each { |private| assert_not_includes text, private }
    end
  end

  test "text written into a query is hidden" do
    assert_equal "SELECT ? WHERE a = ? AND b = ? AND c = ? AND d = ?", Tracing::Spans.sql(sql: "SELECT 1 WHERE a = 'it''s' AND b = 'x' AND c = 42 AND d = 'never closed")
  end

  test "only listed fields are written, and huge game numbers are dropped" do
    with_traces do
      Tracing.record("request", "X", surprise: "private") { |trace| trace[:other] = "private" }
      get "/games/99999999999999999999999"
      assert_not_includes traces.to_json, "private"
      assert_nil traces.last["game"]
      assert_equal 0o600, Tracing.directory.glob("*").sole.stat.mode & 0o777
    end
  end

  test "a made-up request id is replaced" do
    with_traces do
      get game_url(@game), headers: { "X-Request-Id" => "words-from-someone" }
      assert_match Tracing::ID, traces.sole["id"]
      assert_includes response.headers["server-timing"], traces.sole["id"]
    end
  end

  test "a request says how long it took to arrive and to start" do
    with_traces do
      edge = (Time.now.to_f * 1000).to_i - 900
      get game_url(@game), headers: { "X-Edge-Stamp" => "#{edge / 1000} #{edge % 1000} 12 0", "X-Request-Start" => "t=#{edge + 700}", "CF-Ray" => "a71b9a394dbe452a-YUL" }, env: { "puma.request_body_wait" => 3.21 }

      row = traces.sole
      assert_equal [ "a71b9a394dbe452a-YUL", 700, 3.2, 12 ], row.values_at("ray", "line_ms", "body_ms", "player_line_ms")
      assert_in_delta 200, row["front_ms"], 150
    end
  end

  test "times that can't be true are left out" do
    with_traces do
      get game_url(@game), headers: { "X-Edge-Stamp" => "1700000000 5 0 0", "X-Request-Start" => "t=5", "CF-Ray" => "words" }
      get game_url(@game), headers: { "X-Edge-Stamp" => "1700000000 5 0 0", "X-Request-Start" => "t=#{(Time.now.to_f * 1000).to_i}" }

      assert_empty traces.first.slice("ray", "line_ms", "front_ms", "player_line_ms")
      assert_equal [ "front_ms" ], traces.last.slice("ray", "line_ms", "front_ms", "player_line_ms").keys
    end
  end

  test "a crash is named and still raised" do
    with_traces do
      assert_raises(RuntimeError) { Tracing.record("job", "Broken") { raise "private words" } }
      assert_equal "RuntimeError", traces.sole["error"]
      assert_not_includes traces.to_json, "private words"
      assert_nil Tracing.current
    end
  end

  test "a job points back to the request that asked for it" do
    with_traces do
      Tracing.record("request", "Somewhere", id: "abc") { BotTurnJob.perform_later(@game) }
      perform_enqueued_jobs

      job = traces("job").sole
      assert_equal [ "BotTurnJob", "abc", @game.id ], job.values_at("name", "parent", "game")
      assert_equal [ "BotTurnJob" ], traces("request").sole["spans"].filter_map { |span| span["detail"] if span["name"] == "enqueue" }
    end
  end

  test "the minute by minute jobs, health checks and trace uploads leave nothing" do
    with_traces do
      NudgeBotsJob.perform_now
      ShipTracesJob.perform_now
      get "/up"
      post traces_url, params: { rows: [] }, as: :json
      assert_empty traces
    end
  end

  test "a full disk never breaks a page" do
    with_traces do
      replacing(Tracing::Log, :write, ->(_) { raise Errno::ENOSPC }) { get game_url(@game) }
      assert_response :success
    end
  end

  test "nothing is written when traces are off" do
    with_traces(on: false) do
      get game_url(@game)
      assert_empty traces
      assert_nil response.headers["server-timing"]
      assert_select "script[src*=traces]", 0
    end
  end
end
