class Suspension
  attr_reader :user

  def initialize(user)
    @user = user
  end

  def start
    return false if user.admin? || user.bot?

    User.transaction do
      user.update_columns(suspended_at: Time.current)
      leave_games
      Invitation.where(user:).or(Invitation.where(inviter: user)).destroy_all
      PlayerReport.where(reported: user, handled_at: nil).update_all(handled_at: Time.current)
    end
    ActionCable.server.remote_connections.where(current_user: user).disconnect
    true
  end

  def lift
    user.update_columns(suspended_at: nil)
  end

  private

  def leave_games
    user.games.where(status: %i[ pending bidding playing ]).to_a.each do |game|
      game.give_up_seat!(user) if game.pending? || game.public? || game.users.humans.where.not(id: user.id).exists?
    end
  end
end
