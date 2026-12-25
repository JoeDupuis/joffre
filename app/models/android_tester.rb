class AndroidTester < ApplicationRecord
  LINK = "https://play.google.com/apps/internaltest/4701073083649624829"
  LIMIT = 95

  belongs_to :user

  normalizes :email_address, with: ->(address) { address.strip.downcase }

  validates :email_address, presence: true, length: { maximum: 254 }, format: { with: URI::MailTo::EMAIL_REGEXP }

  before_update -> { self.added_at = nil }, if: :email_address_changed?

  scope :waiting_first, -> { includes(:user).order(Arel.sql("added_at IS NOT NULL"), :updated_at) }

  def self.room?
    count < LIMIT
  end

  def added?
    added_at.present?
  end

  def add!(address)
    current = with_lock { email_address == address && update!(added_at: added_at || Time.current) }
    AndroidTesterMailer.welcome(user, address).deliver_later if current
    current
  end
end
