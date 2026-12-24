module Games
  class BotProposalsController < ApplicationController
    include GameScoped

    before_action :require_seat

    def create
      @game.propose_bots!(Current.user)
      redirect_to @game
    rescue ArgumentError, ActiveRecord::RecordInvalid
      redirect_to @game
    end

    def update
      agreed = params[:agreed] == "true"
      matchmaking = Matchmaking.new(@game.turn_limit)
      matchmaking.answer!(@game, Current.user, agreed)
      return redirect_to @game if agreed || Current.player

      redirect_to matchmaking.table_of(Current.user) || root_path, notice: t(".declined")
    rescue ArgumentError, ActiveRecord::RecordInvalid
      redirect_to @game
    end

    private

    def require_seat
      head :not_found unless @game.public? && Current.player
    end
  end
end
