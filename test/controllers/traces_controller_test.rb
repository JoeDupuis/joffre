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
      send_rows({ name: "request", id: REQUEST, path: "/games/#{@game.id}/moves", ms: 812.44, ago: 5000, tap: "a.link to /join/ABCD1234", tap_ms: 12, status: 200 })

      row = traces.sole
      assert_response :no_content
      assert_equal [ "browser", "request", REQUEST, @user.id, @game.id, 812.4, 12, "a.link to /join/[hidden]", "400x800" ], row.values_at("kind", "name", "id", "user", "game", "ms", "tap_ms", "tap", "screen")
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

  test "signed out browsers are refused and keep their way back" do
    with_traces do
      get edit_account_url
      send_rows({ name: "page", path: "/session/new", ms: 5 })
      assert_response :unauthorized
      assert_empty traces("browser")
      post session_url, params: { email_address: @user.email_address, password: "password" }
      assert_redirected_to edit_account_url
    end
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

  def send_rows(*rows)
    post traces_url, params: { rows:, screen: "400x800" }, as: :json
  end
end
