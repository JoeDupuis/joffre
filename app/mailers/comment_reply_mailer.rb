class CommentReplyMailer < ApplicationMailer
  ADDRESS = "contact@joffre.ca"

  helper :comment_replies

  def letter(reply)
    @reply = reply
    @comment = reply.error_report
    I18n.with_locale(reply.user.notification_locale) do
      mail to: reply.user.email_address,
        from: email_address_with_name(ADDRESS, t(".sender", name: reply.author.name)),
        subject: t(".subject")
    end
  end
end
