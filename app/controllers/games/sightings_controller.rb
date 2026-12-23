module Games
  class SightingsController < ApplicationController
    include GameScoped

    before_action :require_authentication

    def create
      number = [ params[:move].to_i, @game.moves.maximum(:number).to_i ].min
      @game.players.where(user: Current.user, seen_move: ...number).update_all(seen_move: number)
      head :no_content
    end
  end
end
