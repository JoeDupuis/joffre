class Session < ApplicationRecord
  FRESH_FOR = 15.minutes
  RENEW_EVERY = 1.day

  belongs_to :user
  has_many :push_subscriptions, dependent: :delete_all

  def fresh?
    created_at > FRESH_FOR.ago
  end

  def renew
    touch if updated_at < RENEW_EVERY.ago
  end
end
