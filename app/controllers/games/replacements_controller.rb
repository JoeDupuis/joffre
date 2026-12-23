module Games
  class ReplacementsController < ApplicationController
    include GameScoped

    before_action :require_owner

    def create
      player = @game.players.find(replacement_params[:player_id])
      user = replacement_params[:user_id] == "bot" ? Bot.free_for(@game) : User.humans.find_by(id: replacement_params[:user_id])

      replaced_self = player.user == Current.user
      @game.replace_player!(player, user)
      redirect_to replaced_self ? games_path : @game, notice: success_message
    rescue ArgumentError, ActiveRecord::RecordInvalid
      redirect_to @game, alert: failure_message
    end

    private

    def require_owner
      head :not_found unless @game.owner == Current.user
    end

    def replacement_params
      params.require(:replacement).permit(:player_id, :user_id)
    end
  end
end
