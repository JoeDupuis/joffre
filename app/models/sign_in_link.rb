class SignInLink < ApplicationRecord
  LIFETIME = 7.days
  EMAIL_LIFETIME = 30.minutes
  CODE_LENGTH = 6
  CODE_ATTEMPTS = 5
  EMAILS = %w[ link code both ].freeze
  MICROSOFT = /@(hotmail|outlook|live|msn)\.[a-z.]+\z/

  belongs_to :user, optional: true

  normalizes :email_address, with: ->(address) { address.strip.downcase }

  validates :email_address, format: { with: URI::MailTo::EMAIL_REGEXP }, length: { maximum: 254 }, if: :emailed?
  validates :user, presence: true, unless: :emailed?

  scope :usable, -> { where(expires_at: Time.current..) }
  scope :waiting_for_code, -> { usable.where.not(code_digest: nil) }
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

    def send_to(email_address, return_to: nil, email: "code")
      token = SecureRandom.base58(24)
      code = code_for(token)
      token_digest = digest(token)
      link = create(email_address: email_address.to_s, return_to:, token_digest:, code_digest: code_digest(token_digest, code), expires_at: EMAIL_LIFETIME.from_now)
      return link unless link.persisted?

      sign_in_email(email, link.email_address, token, code).deliver_later
      link
    end

    def sign_in_email(kind, email_address, token, code)
      case kind
      when "link" then SignInMailer.link(email_address, token)
      when "both" then SignInMailer.both(email_address, token, code)
      else SignInMailer.code(email_address, code)
      end
    end

    def find_usable(token)
      usable.find_by(token_digest: digest(token))
    end

    def cancel_for(user)
      where(user:).or(where(email_address: user.email_address)).delete_all
    end

    def code_for(token)
      secret = Rails.application.key_generator.generate_key("sign-in code")
      number = OpenSSL::HMAC.hexdigest("SHA256", secret, token.to_s).to_i(16) % 10**CODE_LENGTH
      number.to_s.rjust(CODE_LENGTH, "0")
    end

    def digest(token)
      Digest::SHA256.hexdigest(token.to_s)
    end

    def code_digest(salt, code)
      OpenSSL::HMAC.hexdigest("SHA256", Rails.application.secret_key_base, "#{salt}:#{code}")
    end
  end

  def emailed?
    !email_address.nil?
  end

  def microsoft?
    email_address.to_s.match?(MICROSOFT)
  end

  def account
    emailed? ? User.humans.find_by(email_address:) : user
  end

  def code_from(token)
    code = self.class.code_for(token)
    code if code_attempts < CODE_ATTEMPTS && code_digest == self.class.code_digest(token_digest, code)
  end

  def exchange_code(code)
    tries = self.class.usable.where(id:, token_digest:, code_attempts: ...CODE_ATTEMPTS).where.not(code_digest: nil)
    return unless tries.update_all("code_attempts = code_attempts + 1") == 1
    return unless ActiveSupport::SecurityUtils.secure_compare(code_digest, self.class.code_digest(token_digest, code.to_s.gsub(/\D/, "")))

    SecureRandom.base58(24).tap { |token| update!(token_digest: self.class.digest(token), code_digest: nil) }
  end

  def redeem
    return false unless self.class.usable.where(id:, token_digest:).delete_all == 1

    self.class.where(email_address:).delete_all if emailed?
    true
  end
end
