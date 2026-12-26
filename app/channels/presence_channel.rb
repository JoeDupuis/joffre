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

  def latest_move
    seat = player
    transmit({ move: seat.game.turn_number }) if seat
  end

  private

  def player
    current_user.players.find_by(game_id: params[:game_id])
  end
end
