class Friendship < ApplicationRecord
  belongs_to :user
  belongs_to :friend, class_name: "User"

  validates :user_id, uniqueness: { scope: :friend_id }
  validates :friend_id, exclusion: { in: ->(friendship) { [ friendship.user_id ] }, message: :self }

  scope :pending, -> { where(pending: true) }
  scope :accepted, -> { where(pending: false) }
  scope :involving, ->(user) { where(user:).or(where(friend: user)) }

  after_create_commit -> { broadcast_refresh_later_to(friend, :games) }, if: :pending?

  def other(user)
    user_id == user.id ? friend_id : user_id
  end

  def remove!
    return destroy! if pending?

    transaction do
      Friendship.where(user: [ user, friend ], friend: [ user, friend ]).destroy_all
      Invitation.between(user, friend).destroy_all
    end
  end

  def accept!
    transaction do
      update!(pending: false)
      # Create reciprocal friendship if it doesn't exist
      unless Friendship.exists?(user: friend, friend: user)
        Friendship.create!(user: friend, friend: user, pending: false)
      else
        Friendship.find_by(user: friend, friend: user)&.update!(pending: false)
      end
    end
  end
end
