module Games
  class EndVotesController < ApplicationController
    include GameScoped

    before_action :require_player

    def create
      @game.vote_to_end!(Current.player)
      redirect_to @game, notice: success_message
    rescue ArgumentError
      redirect_to @game, alert: failure_message
    end

    def destroy
      @game.withdraw_end_vote!(Current.player)
      redirect_to @game, notice: success_message
    rescue ArgumentError
      redirect_to @game, alert: failure_message
    end

    private

    def require_player
      redirect_to games_path, alert: failure_message unless Current.player
    end
  end
end
