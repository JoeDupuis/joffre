module SessionTestHelper
  def sign_in_as(user)
    Current.session = user.sessions.create!

    ActionDispatch::TestRequest.create.cookie_jar.tap do |cookie_jar|
      cookie_jar.signed[:session_id] = Current.session.id
      cookies[:session_id] = cookie_jar[:session_id]
    end
  end

  def emailed_sign_in_token(email_address)
    perform_enqueued_jobs(only: ActionMailer::MailDeliveryJob) { SignInLink.send_to(email_address, opens_in_app: true) }
    ActionMailer::Base.deliveries.last.text_part.decoded[/token=(\w+)/, 1]
  end

  def sign_out
    Current.session&.destroy!
    cookies.delete(:session_id)
  end
end
