class SignInMailer < ApplicationMailer
  def link(email_address, token, code)
    @token = token
    @code = code
    locale = User.find_by(email_address:)&.locale
    I18n.with_locale(I18n.locale_available?(locale) ? locale : I18n.locale) do
      mail subject: t(".subject"), to: email_address
    end
  end
end
