module Games
  class BidsController < ApplicationController
    include GameScoped

    before_action :require_authentication
    before_action :require_player

    def create
      @bid = @game.place_bid!(
        player: Current.player,
        amount: bid_params[:amount].presence,
        turn: turn_shown
      )

      respond_to do |format|
        if @bid.errors.empty?
          format.html { redirect_to @game }
          format.json { head :no_content }
        else
          format.html { redirect_to @game, alert: failure_message(@bid) }
          format.json { render json: { message: helpers.flash_message("alert", failure_message(@bid)) }, status: :unprocessable_entity }
        end
      end
    rescue Game::OldTurn => e
      respond_to do |format|
        format.html { redirect_to @game, alert: e.message }
        format.json { render json: { message: helpers.flash_message("alert", e.message) }, status: :unprocessable_entity }
      end
    end

    private

    def require_player
      unless Current.player
        redirect_to @game, alert: failure_message
      end
    end

    def bid_params
      params.require(:bid).permit(:amount)
    end
  end
end
