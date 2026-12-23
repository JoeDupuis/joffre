class PresenceChannel < ApplicationCable::Channel
  def subscribed
    reject unless player
  end

  def here
    player&.seen!
  end

  private

  def player
    current_user.players.find_by(game_id: params[:game_id])
  end
end
