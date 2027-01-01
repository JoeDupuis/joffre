require "test_helper"

class ProblemsControllerTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  setup do
    @game = games(:playing_game)
    @user = players(:playing_game_player_one).user
    sign_in_as(@user)
  end

  test "the table menu and the settings offer it" do
    get game_url(@game)
    assert_select "#table-menu a[href='#{new_problem_path(game_id: @game.id)}']"
    get settings_url
    assert_select "a[href='#{new_problem_path}']"
    get root_url
    assert_select "a.feedback-corner[href='#{new_problem_path(from: root_path)}']"
  end

  test "a message is saved with its game, tells the admins and goes back to the game" do
    users(:two).update!(admin: true)

    perform_enqueued_jobs do
      post problem_url, params: { game_id: @game.id, kind: "broken", message: "My card <b>vanished</b>", details: { screen: "400x800", steps: [ [ 2, "tap" ] ] }.to_json }
    end

    assert_redirected_to game_url(@game)
    report = ErrorReport.last
    assert_predicate report, :feedback?
    assert_equal [ @game, @user, [ [ 2, "tap" ] ] ], report.latest_event.then { |event| [ event.game, event.user, event.steps ] }

    email = ActionMailer::Base.deliveries.last
    assert_equal [ users(:two).email_address ], email.to
    assert_match @user.name, email.subject
    assert_match "&lt;b&gt;vanished", email.html_part.decoded
    assert_match error_report_path(report), email.text_part.decoded
  end

  test "an idea sent from the home page is marked as one and goes back there" do
    get new_problem_url(from: root_path)
    assert_select "a[href='#{root_path}']", text: "Back to Dashboard"
    assert_select "input[type=radio][name=kind]", 2

    post problem_url, params: { from: root_path, kind: "idea", message: "Bigger cards" }
    assert_redirected_to root_url
    report = ErrorReport.last
    assert_predicate report, :idea?
    assert_equal "Bigger cards", report.message

    @user.update!(admin: true)
    get player_comments_url
    assert_select "#idea .report-card .message", text: "Bigger cards"
  end

  test "every screen has it in the corner, except its own form and signed-out pages" do
    get friendships_url
    assert_select "body > a.feedback-corner[href='#{new_problem_path(from: friendships_path)}']", text: "Feedback"
    get game_url(@game)
    assert_select "body > a.feedback-corner[href='#{new_problem_path(game_id: @game.id, from: game_path(@game))}']"
    get new_problem_url
    assert_select ".feedback-corner", 0
    sign_out
    get new_session_url
    assert_select ".feedback-corner", 0
  end

  test "the corner never sends anyone back to a page that can't open again" do
    patch account_url, params: { user: { name: "" } }
    assert_response :unprocessable_entity
    assert_select ".feedback-corner[href='#{new_problem_path}']"
    get edit_password_url(@user.password_reset_token)
    assert_select ".feedback-corner", 0
  end

  test "feedback about a game the player hasn't joined goes back to its invitation" do
    other = Game.pending.where.not(id: @user.games).first
    get join_game_url(other.game_code)
    assert_select ".feedback-corner[href*='from=#{CGI.escape(join_game_path(other.game_code))}']"
    post problem_url, params: { game_id: other.id, from: join_game_path(other.game_code) }
    assert_redirected_to join_game_url(other.game_code)
  end

  test "a message from the corner goes back to the page it came from" do
    get new_problem_url(from: friendships_path)
    assert_select "a[href='#{friendships_path}']", text: "Back"

    post problem_url, params: { from: friendships_path, kind: "broken", message: "Stuck" }
    assert_redirected_to friendships_url
    assert_equal friendships_path, ErrorReport.last.latest_event.page
  end

  test "it never leads to another site" do
    [ "//evil.example", "https://evil.example", "javascript:alert(1)", "/\\evil.example", new_problem_path, "/friendships\n//evil.example" ].each do |from|
      get new_problem_url(from:)
      assert_select "a[href='#{settings_path}']", text: "Back to Settings"
      post problem_url, params: { from: }
      assert_redirected_to settings_url
    end
  end

  test "every message stands alone, even without words or scripts" do
    assert_difference("ErrorReport.count", 2) { 2.times { post problem_url, params: { details: "nonsense" } } }
    assert_redirected_to settings_url
  end

  test "a message from the table keeps the code that was on the screen" do
    code = ScreenCode.write(@game.id, 2, 7)
    get new_problem_url(game_id: @game.id, screen_code: code)
    assert_select "input[type=hidden][name=screen_code][value='#{code}']"
    post problem_url, params: { game_id: @game.id, screen_code: code, kind: "broken", message: "Wrong card" }

    report = ErrorReport.last
    assert_equal code, report.latest_event.screen_code
    @user.update!(admin: true)
    get error_report_url(report)
    assert_select ".error-detail", text: /Screen: #{code}/
    get error_report_url(report, format: :json)
    assert_equal code, response.parsed_body["events"].first["screen_code"]
  end

  test "a code that isn't from the game is left out" do
    [ ScreenCode.write(@game.id + 1, 2, 7), "AEIOU", "", "B" * 500 ].each do |code|
      get new_problem_url(game_id: @game.id, screen_code: code)
      assert_select "input[name=screen_code]", 0
      post problem_url, params: { game_id: @game.id, screen_code: code }
      assert_nil ErrorReport.last.latest_event.screen_code
    end
  end

  test "a screenshot is kept with the comment and mentioned in the email" do
    users(:two).update!(admin: true)
    get new_problem_url
    assert_select "form[enctype='multipart/form-data'] input[type=file][name=screenshot]"

    perform_enqueued_jobs { post problem_url, params: { kind: "broken", message: "Look", screenshot: picture_upload } }

    assert_redirected_to settings_url
    assert_equal "Thank you! We got it.", flash[:notice]
    screenshot = ErrorReport.last.latest_event.screenshot
    assert_equal [ @user, picture ], [ screenshot.user, screenshot.image ]
    email = ActionMailer::Base.deliveries.last
    [ email.html_part, email.text_part ].each { |part| assert_match "They added a screenshot.", part.decoded }
  end

  test "a comment is never lost because of its screenshot" do
    [ picture_upload("<svg></svg>"), picture_upload("0" * (Screenshot::UPLOAD_LIMIT + 1)), "words" ].each do |screenshot|
      assert_difference("ErrorReport.count") { post problem_url, params: { message: "Look", screenshot: } }
      assert_match "the screenshot didn't come through", flash[:alert]
    end
    with_broken_cell do
      assert_difference("ErrorReport.feedback.count") { post problem_url, params: { message: "Look", screenshot: picture_upload } }
      assert_match "the screenshot didn't come through", flash[:alert]
    end
    assert_equal 0, Screenshot.count
  end

  test "someone else's game is left out" do
    other = Game.where.not(id: @user.games).first
    post problem_url, params: { game_id: other.id }
    assert_redirected_to settings_url
    assert_nil ErrorReport.last.latest_event.game
  end
end
