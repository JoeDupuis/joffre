class DashboardController < ApplicationController
  include ConsistentReads

  read_consistently only: :index

  def index
    @invitations = Current.user.invitations_to_answer
    @your_turn_games = (@games = Current.user.listed_games.unfinished.to_a).select do |game|
      game.turn_player&.user_id == Current.user.id
    end
  end
end
