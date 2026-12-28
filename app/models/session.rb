class Session < ApplicationRecord
  FRESH_FOR = 15.minutes
  RENEW_EVERY = 1.day

  belongs_to :user
  has_many :push_subscriptions, dependent: :delete_all

  def fresh?
    created_at > FRESH_FOR.ago
  end

  def renew(current_agent)
    now_marked = Device.new(current_agent).marked?
    return if updated_at >= RENEW_EVERY.ago && (!now_marked || Device.new(user_agent).marked?)

    update!(updated_at: Time.current, user_agent: now_marked ? current_agent : user_agent)
  end
end
