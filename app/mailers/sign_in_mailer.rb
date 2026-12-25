class SignInMailer < ApplicationMailer
  def link(email_address, token)
    @token = token
    send_to email_address
  end

  def code(email_address, code)
    @code = code
    send_to email_address
  end

  def both(email_address, token, code)
    @token = token
    @code = code
    send_to email_address, code:
  end

  private

  def send_to(email_address, **words)
    locale = User.find_by(email_address:)&.locale
    I18n.with_locale(I18n.locale_available?(locale) ? locale : I18n.locale) do
      mail subject: t(".subject", **words), to: email_address
    end
  end
end
