require "test_helper"

class CommentRepliesControllerTest < ActionDispatch::IntegrationTest
  include ActionMailer::TestHelper

  setup do
    users(:one).update!(admin: true)
    @writer = users(:two)
    @comment = ErrorReport.record_message(:feedback, "My turn never came", user: @writer)
  end

  test "a reply is emailed to the player, kept with the comment and marks it as seen" do
    sign_in_as(users(:one))

    assert_enqueued_email_with(CommentReplyMailer, :letter, args: ->(args) { args.sole.body == "It is fixed." }) { send_reply("  It is fixed.  ") }

    assert_redirected_to player_comments_url
    assert_equal "Sent to #{@writer.name}.", flash[:notice]
    assert_not @comment.reload.unseen?
    get player_comments_url
    assert_select ".seen-reports .reply .body", text: "It is fixed."
  end

  test "an empty reply is not sent" do
    sign_in_as(users(:one))

    assert_no_enqueued_emails { send_reply("   ") }
    assert_redirected_to error_report_url(@comment)
    assert @comment.reload.unseen?
  end

  test "nobody can be written to once the account is gone" do
    @comment.events.update_all(user_id: nil)
    sign_in_as(users(:one))

    get player_comments_url
    assert_select ".report-card", 1
    assert_select ".comment-talk", 0
    assert_no_enqueued_emails { send_reply("Hello") }
    assert_redirected_to player_comments_url
  end

  test "errors have no reply box and refuse replies" do
    error = ErrorReport.record_from_browser(name: "Oops", user: @writer)
    sign_in_as(users(:one))

    get error_report_url(error)
    assert_select ".comment-talk", 0
    post player_comment_replies_url(error), params: { comment_reply: { body: "Hello" } }
    assert_response :not_found
  end

  test "other players cannot reply" do
    sign_in_as(@writer)

    assert_no_enqueued_emails { send_reply("Hello") }
    assert_response :not_found
  end

  private

  def send_reply(body)
    post player_comment_replies_url(@comment), params: { comment_reply: { body: } }
  end
end
