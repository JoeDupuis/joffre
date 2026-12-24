module Games
  class BotsController < ApplicationController
    include GameScoped

    before_action :require_owner

    def create
      @game.seat_bots!(params[:fill] ? Game::SEATS : 1, team: params[:team].to_i)
      redirect_to @game, notice: success_message
    rescue ArgumentError, ActiveRecord::RecordInvalid
      redirect_to @game, alert: failure_message
    end

    private

    def require_owner
      head :not_found unless @game.owner == Current.user
    end
  end
end
