class Session < ApplicationRecord
  FRESH_FOR = 15.minutes

  belongs_to :user
  has_many :push_subscriptions, dependent: :delete_all

  def fresh?
    created_at > FRESH_FOR.ago
  end
end
