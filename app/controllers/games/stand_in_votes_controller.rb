module Games
  class StandInVotesController < ApplicationController
    include GameScoped

    before_action :require_player

    def create
      @game.vote_for_stand_in!(Current.user, params[:player_id])
      redirect_to @game, notice: success_message
    rescue ArgumentError
      redirect_to @game, alert: failure_message
    end

    def destroy
      @game.withdraw_stand_in_vote!(Current.user)
      redirect_to @game, notice: success_message
    end

    private

    def require_player
      redirect_to games_path, alert: failure_message unless Current.player
    end
  end
end
