class OnlineChannel < ApplicationCable::Channel
  self.traced = false

  def here
    current_user.here!
  end

  def friends
    transmit({ online: current_user.online_friend_ids })
  end
end
