class Silence < ApplicationRecord
  belongs_to :user
  belongs_to :other, class_name: "User"

  validates :other_id, exclusion: { in: ->(silence) { [ silence.user_id ] } }

  scope :blocked, -> { where(blocked: true) }
  scope :between, ->(user, others) { where(user:, other: others).or(where(user: others, other: user)) }

  after_create :separate, if: :blocked?
  after_update :separate, if: :saved_change_to_blocked?
  after_commit :refresh_your_tables

  private

  def separate
    return unless blocked?

    Friendship.where(user: [ user, other ], friend: [ user, other ]).destroy_all
    Invitation.between(user, other).destroy_all
    other.invitations.where(game_id: user.players.select(:game_id)).destroy_all
  end

  def refresh_your_tables
    return if destroyed_by_association

    user.players.where(game_id: other.players.select(:game_id)).or(user.players.where(game_id: other.messages.select(:game_id))).each do |player|
      CallChannel.hush(player.game_id, user)
      Turbo::StreamsChannel.broadcast_action_to(player, :sightings, action: :talk)
    end
    broadcast_refresh_later_to(user, :games)
  end
end
