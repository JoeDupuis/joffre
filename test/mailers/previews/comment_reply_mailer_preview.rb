class CommentReplyMailerPreview < ActionMailer::Preview
  def letter
    CommentReplyMailer.letter(CommentReply.last)
  end
end
