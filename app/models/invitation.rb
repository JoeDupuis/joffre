class Invitation < ApplicationRecord
  belongs_to :game
  belongs_to :user
  belongs_to :inviter, class_name: "User"
  broadcasts_refreshes_to :game

  enum :status, { pending: 0, declined: 1 }

  validates :user_id, uniqueness: { scope: :game_id }
  validates :team, inclusion: { in: [ 1, 2 ] }

  after_commit :refresh_invitee_lists

  scope :answerable, -> {
    pending.joins(:game).merge(Game.pending)
      .where("(SELECT COUNT(*) FROM players WHERE players.game_id = invitations.game_id) < ?", Game::SEATS)
  }
  scope :between, ->(user, other) { where(user:, inviter: other).or(where(user: other, inviter: user)) }

  def managed_by?(person)
    inviter == person || game.owner == person
  end

  private

  def refresh_invitee_lists
    broadcast_refresh_later_to(user, :games)
  end
end
