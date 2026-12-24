require "test_helper"

class TracesControllerTest < ActionDispatch::IntegrationTest
  setup do
    @game = games(:playing_game)
    @user = players(:playing_game_player_one).user
  end

  test "saves what the browser timed" do
    sign_in_as(@user)
    with_traces do
      send_rows({ name: "request", id: "abc-1", path: "/games/#{@game.id}/moves", ms: 812.44, ago: 5000, tap: "a.link to /join/ABCD1234", tap_ms: 12, status: 200 })

      row = traces.sole
      assert_response :no_content
      assert_equal [ "browser", "request", "abc-1", @user.id, @game.id, 812.4, 12, "a.link to /join/[hidden]", "400x800" ], row.values_at("kind", "name", "id", "user", "game", "ms", "tap_ms", "tap", "screen")
      assert_in_delta 5, Time.current - Time.parse(row["time"]), 2
    end
  end

  test "signed out browsers count too" do
    with_traces do
      send_rows({ name: "page", path: "/session/new", ms: 5 })
      assert_nil traces.sole["user"]
    end
  end

  test "ignores what it does not know and survives odd rows" do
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

  test "an error key reads the list and the files" do
    key = @user.tap { |user| user.update!(admin: true) }.new_error_key!
    with_traces do
      Tracing.note("job", "Something")
      get traces_url, headers: { "Authorization" => "Bearer #{key}" }
      link = response.body.lines(chomp: true).sole
      get link, headers: { "Authorization" => "Bearer #{key}" }
      assert_equal "Something", JSON.parse(response.body)["name"]
      get "/traces/2020-01-01T0000.jsonl", headers: { "Authorization" => "Bearer #{key}" }
      assert_response :not_found
    end
  end

  test "nobody else reads them" do
    get traces_url, headers: { "Authorization" => "Bearer nope" }
    assert_redirected_to new_session_url
    sign_in_as(@user)
    get traces_url
    assert_response :not_found
  end

  private

  def send_rows(*rows)
    post traces_url, params: { rows:, screen: "400x800" }, as: :json
  end
end
