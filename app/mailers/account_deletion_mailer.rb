class AccountDeletionMailer < ApplicationMailer
  def confirmation(user, token)
    @user = user
    @token = token
    I18n.with_locale(user.locale.presence || I18n.locale) do
      mail subject: t(".subject"), to: user.email_address
    end
  end
end
