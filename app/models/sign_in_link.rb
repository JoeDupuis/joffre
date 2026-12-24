class SignInLink < ApplicationRecord
  LIFETIME = 7.days

  belongs_to :user

  scope :usable, -> { where(expires_at: Time.current..) }

  class << self
    def issue(user)
      SecureRandom.base58(24).tap do |token|
        transaction do
          where(user:).delete_all
          create!(user:, token_digest: digest(token), expires_at: LIFETIME.from_now)
        end
      end
    end

    def find_usable(token)
      usable.find_by(token_digest: digest(token))
    end

    private

    def digest(token)
      Digest::SHA256.hexdigest(token.to_s)
    end
  end

  def redeem
    self.class.usable.where(id:, token_digest:).delete_all == 1
  end
end
