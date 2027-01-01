require "test_helper"

class ScreenshotsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @comment = ErrorReport.record_message(:feedback, "Look", user: users(:two), screenshot: Screenshot.new(user: users(:two), image: "jpeg"))
    @plain = ErrorReport.record_message(:idea, "Bigger cards", user: users(:two))
  end

  test "admins see it with the comment" do
    users(:one).update!(admin: true)
    sign_in_as(users(:one))

    [ player_comments_url, error_report_url(@comment) ].each do |page|
      get page
      assert_select ".screenshot-view img[src='#{player_comment_screenshot_path(@comment)}']", 1
    end
    get error_report_url(@plain)
    assert_select ".screenshot-view", 0

    get player_comment_screenshot_url(@comment)
    assert_equal [ "jpeg", "image/jpeg" ], [ response.body, response.media_type ]
    get player_comment_screenshot_url(@plain)
    assert_response :not_found
  end

  test "nobody else can open it, not even the player who sent it" do
    get player_comment_screenshot_url(@comment)
    assert_redirected_to new_session_url(back: player_comment_screenshot_path(@comment))
    sign_in_as(users(:two))
    get player_comment_screenshot_url(@comment)
    assert_response :not_found
  end

  test "it goes away with the comment and after 30 days" do
    assert_difference("Screenshot.count", -1) { @comment.destroy! }

    old = ErrorReport.record_message(:feedback, "Old", user: users(:two), screenshot: Screenshot.new(user: users(:two), image: "jpeg"))
    travel 31.days
    assert_difference("Screenshot.count", -1) { ErrorReport.prune }
    assert_not ErrorReport.exists?(old.id)
  end
end
