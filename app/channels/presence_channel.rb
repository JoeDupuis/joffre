class PresenceChannel < ApplicationCable::Channel
  self.traced = false

  def subscribed
    reject unless player
  end

  def here
    player&.seen!
  end

  def waiting
    player&.still_waiting!
  end

  private

  def player
    current_user.players.find_by(game_id: params[:game_id])
  end
end
