class CommentRepliesController < ApplicationController
  include AdminOnly

  def create
    comment = ErrorReport.written.find(params[:player_comment_id])
    return redirect_to player_comments_path, alert: t(".no_account") unless comment.writer

    reply = comment.replies.build(body: params.expect(comment_reply: [ :body ])[:body], user: comment.writer, author: Current.user)
    return redirect_to error_report_path(comment), alert: failure_message unless reply.save

    ErrorReport.where(id: comment).acknowledge
    redirect_to player_comments_path, notice: t(".success", name: reply.user.name)
  end
end
