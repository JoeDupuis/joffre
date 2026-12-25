class AndroidTesterMailer < ApplicationMailer
  def welcome(user, address)
    @user = user
    @address = address
    I18n.with_locale(user.notification_locale) do
      mail subject: t(".subject"), to: address
    end
  end
end
