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
  end

  test "a message is saved with its game, tells the admins and goes back to the game" do
    users(:two).update!(admin: true)

    perform_enqueued_jobs do
      post problem_url, params: { game_id: @game.id, message: "My card <b>vanished</b>", details: { screen: "400x800", steps: [ [ 2, "tap" ] ] }.to_json }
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

  test "every message stands alone, even without words or scripts" do
    assert_difference("ErrorReport.count", 2) { 2.times { post problem_url, params: { details: "nonsense" } } }
    assert_redirected_to settings_url
  end

  test "someone else's game is left out" do
    other = Game.where.not(id: @user.games).first
    post problem_url, params: { game_id: other.id }
    assert_redirected_to settings_url
    assert_nil ErrorReport.last.latest_event.game
  end
end
