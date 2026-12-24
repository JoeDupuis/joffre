class EmailChange
  LIFETIME = 30.minutes

  attr_reader :user, :email_address

  class << self
    def request(user, email_address)
      token = verifier.generate([ user.id, user.email_address, email_address ], expires_in: LIFETIME)
      EmailChangeMailer.confirmation(user, email_address, token).deliver_later
    end

    def find(token)
      user_id, from, email_address = verifier.verified(token.to_s)
      user = User.find_by(id: user_id, email_address: from) if user_id
      new(user, email_address) if user
    end

    private

    def verifier
      Rails.application.message_verifier(:email_change)
    end
  end

  def initialize(user, email_address)
    @user = user
    @email_address = email_address
  end

  def confirm
    user.update(email_address:)
  rescue ActiveRecord::RecordNotUnique
    false
  end
end
