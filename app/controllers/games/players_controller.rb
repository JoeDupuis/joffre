module Games
  class PlayersController < ApplicationController
    before_action :require_authentication
    before_action :set_player, only: [ :update, :destroy ]
    before_action :ensure_owner, only: [ :update ]
    before_action :ensure_game_not_started, only: [ :update ]

    def new
      @game = Game.find_by(game_code: params[:game_code].upcase) if params[:game_code].present?
      return redirect_to @game if @game&.users&.include?(Current.user)

      flash.now[:alert] = failure_message if params[:game_code].present? && @game.nil?
      @player = Player.new(game: @game)
    end

    def create
      @game = Game.find_by(game_code: player_params[:game_code]&.upcase)
      @player = Player.new(game: @game, user: Current.user, password: player_params[:password])

      if @game ? @game.with_lock { @player.save } : @player.save
        redirect_to @game, notice: success_message(@player)
      else
        render :new, status: :unprocessable_entity
      end
    end

    def update
      if @player.update(update_player_params)
        redirect_to @player.game, notice: success_message(@player)
      else
        head :unprocessable_entity
      end
    end

    def destroy
      unless @player.game.pending?
        head :unprocessable_entity
        return
      end

      if @player.user == Current.user
        @player.destroy
        redirect_to games_path, notice: success_message(@player)
      elsif @player.game.owner == Current.user
        game = @player.game
        @player.destroy
        redirect_to game_path(game), notice: success_message(@player)
      else
        head :not_found
      end
    end

    private

    def set_player
      @player = Player.find(params[:id])
    end

    def ensure_owner
      head :forbidden unless @player.game.owner == Current.user
    end

    def ensure_game_not_started
      head :unprocessable_entity unless @player.game.pending?
    end

    def player_params
      params.require(:player).permit(:game_code, :password)
    end

    def update_player_params
      params.require(:player).permit(:team)
    end
  end
end
