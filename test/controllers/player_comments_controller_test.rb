require "test_helper"

class PlayerCommentsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @error = ErrorReport.create!(fingerprint: "a", error_class: "RuntimeError", message: "boom", last_occurred_at: Time.current)
    @problem = ErrorReport.record_message(:feedback, "<b>My turn</b> never came", user: users(:two))
    @idea = ErrorReport.record_message(:idea, "Bigger cards", user: users(:two))
    sign_in_as(users(:one))
  end

  test "other players cannot see the comments" do
    get player_comments_url
    assert_response :not_found
  end

  test "comments, ideas and errors each have their own list" do
    users(:one).update!(admin: true)

    get settings_url
    assert_select "a[href='#{player_comments_path}']"

    get player_comments_url
    assert_select ".report-card", 2
    assert_select "#feedback .report-card .title", text: "##{@problem.id} #{users(:two).name}"
    assert_select "#feedback .report-card .message", text: "<b>My turn</b> never came"
    assert_select "#idea .report-card .message", text: "Bigger cards"

    get error_reports_url
    assert_select ".game-item", 1
    assert_select ".game-item .title", text: "##{@error.id} RuntimeError"

    get error_reports_url(format: :json)
    assert_equal [ @error, @problem, @idea ].map(&:id).sort, response.parsed_body.pluck("id").sort
  end

  test "a comment stays listed after its player is gone" do
    users(:one).update!(admin: true)
    @idea.events.update_all(user_id: nil)

    get player_comments_url
    assert_select "#idea .report-card .title", text: "##{@idea.id} This account no longer exists."
  end

  test "opening or removing a comment leads back to the comments" do
    users(:one).update!(admin: true)

    get error_report_url(@idea)
    assert_select "a[href='#{player_comments_path}']", text: "Back to the comments"
    delete error_report_url(@idea)
    assert_redirected_to player_comments_url
    assert_equal "Comment removed.", flash[:notice]

    get error_report_url(@error)
    assert_select "a[href='#{error_reports_path}']", text: "Back to the errors"
  end
end
