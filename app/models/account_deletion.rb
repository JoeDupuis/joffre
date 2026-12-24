class AccountDeletion
  LIFETIME = 30.minutes

  attr_reader :user

  class << self
    def request(user)
      token = verifier.generate([ user.id, user.email_address ], expires_in: LIFETIME)
      AccountDeletionMailer.confirmation(user, token).deliver_later
    end

    def find(token)
      user_id, email_address = verifier.verified(token.to_s)
      user = User.humans.find_by(id: user_id, email_address:) if user_id
      new(user) if user
    end

    private

    def verifier
      Rails.application.message_verifier(:account_deletion)
    end
  end

  def initialize(user)
    @user = user
  end

  def perform
    User.transaction do
      user.games.to_a.each { |game| game.give_up_seat!(user) }
      SignInLink.cancel_for(user)
      User.find(user.id).destroy!
    end
    ActionCable.server.remote_connections.where(current_user: user).disconnect
  end
end
