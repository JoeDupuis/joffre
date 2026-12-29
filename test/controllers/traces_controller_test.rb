require "test_helper"

class TracesControllerTest < ActionDispatch::IntegrationTest
  REQUEST = "1d12925d-ecdd-4dd6-9a2f-b73d4e5c3cfc"

  setup do
    @game = games(:playing_game)
    @user = players(:playing_game_player_one).user
  end

  test "saves what the browser timed" do
    sign_in_as(@user)
    with_traces do
      send_rows({ name: "request", id: REQUEST, path: "/games/#{@game.id}/moves", ms: 812.44, edge_ms: 23, origin_ms: 245, ago: 5000, tap: "a.link to /join/ABCD1234", tap_ms: 12, status: 200 })

      row = traces.sole
      assert_response :no_content
      assert_equal [ "browser", "request", REQUEST, @user.id, @game.id, 812.4, 12, "a.link to /join/[hidden]", "400x800" ], row.values_at("kind", "name", "id", "user", "game", "ms", "tap_ms", "tap", "screen")
      assert_equal [ 23, 245 ], row.values_at("edge_ms", "origin_ms")
      assert_in_delta 5, Time.current - Time.parse(row["time"]), 2
    end
  end

  test "keeps only taps and addresses shaped like ours" do
    sign_in_as(@user)
    kept = [ "button.slot.-playable [pointerdown->hand#grab click->hand#click:prevent] in form /games/12/plays", "input#player_game_code", "a to https://x" ]
    with_traces do
      [ *kept, "my name is Joe", "button [my name is Joe]", "a to /x and words" ].each { |tap| send_rows({ name: "tap", tap:, path: "/games and words" }) }
      assert_equal 3, traces.filter_map { |row| row["tap"] }.size
      assert_equal kept.first(2), traces.filter_map { |row| row["tap"] }.first(2)
      assert_empty traces.filter_map { |row| row["path"] }
    end
  end

  test "addresses stay out of the server log" do
    sign_in_as(@user)
    log = StringIO.new
    before = ActionController::Base.logger
    ActionController::Base.logger = ActiveSupport::Logger.new(log)
    with_traces { send_rows({ name: "page", path: "/join/ABCD1234" }) }
    assert_includes log.string, "TracesController"
    assert_not_includes log.string, "ABCD1234"
  ensure
    ActionController::Base.logger = before
  end

  test "signed out browsers are recorded without a player and keep their way back" do
    with_traces do
      get edit_account_url
      send_rows({ name: "page", path: "/session/new", ms: 5 }, visit: REQUEST)
      assert_response :no_content
      row = traces("browser").sole
      assert_equal [ "/session/new", REQUEST ], row.values_at("path", "visit")
      assert_not row.key?("user")
      post session_url, params: { email_address: @user.email_address, password: "password" }
      assert_redirected_to edit_account_url
    end
  end

  test "signed out browsers get less room" do
    with_traces do
      post traces_url, params: { rows: [ "a" * 40_000 ] }, as: :json
      assert_response :content_too_large

      room = Tracing::Log::VISITORS_LIMIT
      Tracing::Log.send(:remove_const, :VISITORS_LIMIT)
      Tracing::Log.const_set(:VISITORS_LIMIT, 1)
      sign_in_as(@user)
      2.times { send_rows({ name: "came back" }) }
      sign_out
      2.times { send_rows({ name: "offline" }) }
      assert_equal [ "came back", "came back", "offline" ], traces("browser").map { |row| row["name"] }.sort
    ensure
      Tracing::Log.send(:remove_const, :VISITORS_LIMIT)
      Tracing::Log.const_set(:VISITORS_LIMIT, room)
    end
  end

  test "bots leave nothing" do
    with_traces do
      post traces_url, params: { rows: [ { name: "error" } ] }, as: :json, headers: { "User-Agent" => "Mozilla/5.0 (compatible; Googlebot/2.1)" }
      assert_response :no_content
      assert_empty traces("browser")
    end
  end

  test "what happened before signing in is not put on the player" do
    sign_in_as(@user)
    with_traces do
      send_rows({ name: "offline", player: nil }, { name: "offline", player: @user.id + 1 }, { name: "offline" })
      assert_equal [ nil, nil, @user.id ], traces("browser").sort_by { |row| row["user"].to_i }.map { |row| row["user"] }
    end
  end

  test "another site's form can't add rows" do
    with_traces do
      post traces_url, params: { rows: [ { name: "offline" } ] }
      assert_response :unsupported_media_type
      assert_empty traces("browser")
    end
  end

  test "keeps what the browser said, without anyone's words" do
    with_traces do
      send_rows(
        { name: "error", error: "TypeError", detail: "undefined is not an object (evaluating 'this.link.pc')", place: "call.js:12:3" },
        { name: "console", level: "warn", detail: %(Unexpected “hello my friend” from joe@example.com at https://joffre.test/join/ABCD1234?code=1) },
        { name: "console", detail: %(Bad value 'I don't know her' or ‘Alice’, codes 482 913 ABCD1234 k7qx2m, josé@example.com « Bonjour Alice », then "he said "hi" to Bob) },
        { name: "error", error: "my name is Joe", place: "/etc/passwd", level: "words" }
      )

      error, console, quoted, odd = traces("browser")
      assert_equal [ "TypeError", "undefined is not an object (evaluating 'this.link.pc')", "call.js:12:3" ], error.values_at("error", "detail", "place")
      assert_equal [ "warn", "Unexpected [hidden] from [email] at https://[hidden]/join/[hidden]" ], console.values_at("level", "detail")
      assert_equal "Bad value [hidden] or [hidden], codes [hidden] [hidden] [hidden], [email] [hidden], then [hidden]", quoted["detail"]
      assert_equal [ nil, nil, nil ], odd.values_at("error", "place", "level")
    end
  end

  test "a message shown to the player is kept as its name, never its words" do
    with_traces do
      [ I18n.t("passkey_sessions.button.failed"), I18n.t("games.call.refused", locale: :fr), "Alice was invited.", "Password is too short (minimum is 8 characters)", "Hello from Alice" ].each do |detail|
        send_rows({ name: "message", detail: })
      end

      assert_equal [ "passkey_sessions.button.failed", "games.call.refused", "games.invitations.create.success", "errors.messages.too_short.other", nil ], traces("browser").map { |row| row["message"] }
      assert_not_includes traces("browser").to_json, "Alice"
      assert_empty traces("browser").filter_map { |row| row["detail"] }
    end
  end

  test "every event the browser code tells about is on the list" do
    told = Rails.root.glob("app/javascript/**/*.js").flat_map { |path| path.read.scan(/\b(?:happened\?*\.?|tell)\("([^"]+)"/) }.flatten.uniq
    assert_operator told.size, :>, 15
    assert_empty told - BrowserTrace::EVENTS
  end

  test "hides every part of an address that is not plain" do
    assert_equal "a.x to /join/[hidden] in form /games/12/plays", BrowserTrace.clean("a.x to /join/ABCD1234 in form /games/12/plays")
    assert_equal "/x/[hidden]/[hidden]", BrowserTrace.clean("/x/a@b.co/99999999999999999999")
  end

  test "ignores what it does not know and survives odd rows" do
    sign_in_as(@user)
    with_traces do
      send_rows({ name: "other" }, "junk", nil, [ 1 ], { name: { a: 1 } }, { name: "tap", id: { a: 1 }, ms: "1", ago: "x", path: [ 1 ], extra: "words" }, { name: "tap", ms: -5, ago: 1e300, id: "has space" })
      assert_response :no_content
      assert_equal 2, traces.size
      assert_not_includes traces.to_json, "words"

      post traces_url, params: { rows: { a: 1 }, release: [ 1 ] }, as: :json
      assert_response :no_content
      post traces_url, params: { rows: [ "a" * 70_000 ] }, as: :json
      assert_response :content_too_large
    end
  end

  private

  def send_rows(*rows, **shared)
    rows = rows.map { |row| row.is_a?(Hash) ? { player: Current.user&.id, **row } : row }
    post traces_url, params: { **shared, rows:, screen: "400x800" }, as: :json
  end
end
