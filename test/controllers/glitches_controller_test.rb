require "test_helper"

class GlitchesControllerTest < ActionDispatch::IntegrationTest
  AGENT = "Mozilla/5.0 (Linux; Android 16; Pixel 9) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/158.0.0.0 Mobile Safari/537.36"
  STACK = "TypeError: x is null\n    at show (https://joffre.test/assets/controllers/live_table_controller-0a1b2c3d.js:169:20)"

  setup do
    @game = games(:playing_game)
    @user = players(:playing_game_player_one).user
  end

  test "saves who hit it, where, on what and what they did" do
    sign_in_as(@user)
    report_glitch(page: "/games/#{@game.id}", steps: [ [ 4, "tap button.slot" ], [ 1, "GET /sign-in?token=secret 500" ], "junk" ], release: "abc", screen: "400x800", ago: 60)

    assert_response :no_content
    report = ErrorReport.last
    event = report.latest_event
    assert_predicate report, :browser?
    assert_equal "TypeError: x is null\nat show (controllers/live_table_controller.js:169:20)", report.backtrace
    assert_equal [ @user, @game, "/games/#{@game.id}", "abc", "400x800" ], [ event.user, event.game, event.page, event.release, event.screen ]
    assert_equal "Android, Chrome 158", event.device
    assert_equal [ [ 4, "tap button.slot" ], [ 1, "GET /sign-in 500" ] ], event.steps
    assert_in_delta 60, Time.current - event.created_at, 5
  end

  test "tells the app from a browser" do
    cookies["opened_in"] = "app"
    report_glitch
    assert_equal "Android app, web view 158", ErrorReport.last.latest_event.device

    cookies["opened_in"] = "browser"
    report_glitch
    assert_equal "Android browser, Chrome 158", ErrorReport.last.latest_event.device
  end

  test "signed out players are caught too" do
    report_glitch
    assert_nil ErrorReport.last.latest_event.user
  end

  test "does not name a game the player is not in" do
    sign_in_as(User.create!(name: "New", email_address: "new@example.com"))
    report_glitch(page: "/games/#{@game.id}")
    assert_nil ErrorReport.last.latest_event.game
  end

  test "groups the same glitch across releases, lines and numbers" do
    assert_difference("ErrorReport.count", 1) do
      report_glitch(message: "game 12 broke")
      report_glitch(message: "game 7 broke", stack: STACK.sub("0a1b2c3d", "ffffffff").sub("169", "175"))
    end
    assert_equal 2, ErrorReport.last.occurrences
  end

  test "adds the steps to the server error behind a failed request" do
    sign_in_as(@user)
    report = ErrorReport.record(RuntimeError.new("boom"), user: @user, request_id: "abc-1")

    assert_no_difference("ErrorReport.count") { report_glitch(request_id: "abc-1", steps: [ [ 1, "tap" ] ]) }
    assert_equal [ [ 1, "tap" ] ], report.latest_event.steps
  end

  test "refuses huge reports and survives odd ones" do
    report_glitch(message: "a" * 70_000)
    assert_response :content_too_large

    [ { name: { a: 1 }, steps: { a: 1 } }, { ago: [ 1 ] }, { ago: true }, { steps: [ [ [ 1 ], "x" ], [ nil, "y" ], 3 ] } ].each do |odd|
      report_glitch(**odd)
      assert_response :no_content
    end
  end

  private

  def report_glitch(**details)
    post glitches_url, params: { name: "TypeError", message: "x is null", stack: STACK, **details }, as: :json, headers: { "User-Agent" => AGENT }
  end
end
