module Games
  class PlaysController < ApplicationController
    include GameScoped

    before_action :require_authentication
    before_action :require_player

    def create
      card = Current.player.cards.find(play_params[:card_id])

      begin
        @game.play_card!(card)
        respond_to do |format|
          format.html { redirect_to @game }
          format.json { head :no_content }
        end
      rescue ArgumentError => e
        respond_to do |format|
          format.html { redirect_to @game, alert: e.message }
          format.json { render json: { message: helpers.flash_message("alert", e.message) }, status: :unprocessable_entity }
        end
      end
    end

    private

    def require_player
      unless Current.player
        redirect_to @game, alert: failure_message
      end
    end

    def play_params
      params.require(:play).permit(:card_id)
    end
  end
end
