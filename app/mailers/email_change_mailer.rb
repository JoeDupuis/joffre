class EmailChangeMailer < ApplicationMailer
  def confirmation(user, email_address, token)
    @user = user
    @token = token
    I18n.with_locale(user.locale.presence || I18n.locale) do
      mail subject: t(".subject"), to: email_address
    end
  end
end
