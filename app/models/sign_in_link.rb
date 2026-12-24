class SignInLink < ApplicationRecord
  LIFETIME = 7.days
  EMAIL_LIFETIME = 30.minutes

  belongs_to :user, optional: true

  normalizes :email_address, with: ->(address) { address.strip.downcase }

  validates :email_address, format: { with: URI::MailTo::EMAIL_REGEXP }, length: { maximum: 254 }, if: :emailed?
  validates :user, presence: true, unless: :emailed?

  scope :usable, -> { where(expires_at: Time.current..) }
  scope :expired, -> { where(expires_at: ...Time.current) }

  class << self
    def issue(user)
      SecureRandom.base58(24).tap do |token|
        transaction do
          where(user:).delete_all
          create!(user:, token_digest: digest(token), expires_at: LIFETIME.from_now)
        end
      end
    end

    def send_to(email_address, return_to: nil)
      token = SecureRandom.base58(24)
      link = create(email_address: email_address.to_s, return_to:, token_digest: digest(token), expires_at: EMAIL_LIFETIME.from_now)
      SignInMailer.link(link.email_address, token).deliver_later if link.persisted?
      link
    end

    def find_usable(token)
      usable.find_by(token_digest: digest(token))
    end

    def cancel_for(user)
      where(user:).or(where(email_address: user.email_address)).delete_all
    end

    private

    def digest(token)
      Digest::SHA256.hexdigest(token.to_s)
    end
  end

  def emailed?
    !email_address.nil?
  end

  def account
    emailed? ? User.humans.find_by(email_address:) : user
  end

  def redeem
    return false unless self.class.usable.where(id:, token_digest:).delete_all == 1

    self.class.where(email_address:).delete_all if emailed?
    true
  end
end
