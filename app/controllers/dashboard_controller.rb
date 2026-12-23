class DashboardController < ApplicationController
  def index
    @your_turn_games = Current.user.games.includes(:round_scores, players: :user).order(created_at: :desc).select do |game|
      game.turn_player&.user_id == Current.user.id
    end
  end
end
