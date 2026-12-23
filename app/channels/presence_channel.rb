class PresenceChannel < ApplicationCable::Channel
  def subscribed
    reject unless player
  end

  def here
    player&.seen!(watching: true)
  end

  def away
    player&.seen!(watching: false)
  end

  def unsubscribed
    away
  end

  private

  def player
    current_user.players.find_by(game_id: params[:game_id])
  end
end
