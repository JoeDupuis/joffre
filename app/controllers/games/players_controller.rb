module Games
  class PlayersController < ApplicationController
    include SharedLink

    REMEMBERED_GAMES = 10

    before_action :set_player, only: [ :update, :destroy ]
    before_action :ensure_owner, only: [ :update ]
    before_action :ensure_game_not_started, only: [ :update ]

    def new
      @game = Game.with_code(params[:game_code])
      return redirect_to @game if @game&.users&.include?(Current.user)

      flash.now[:alert] = failure_message if params[:game_code].present? && @game.nil?
      @player = Player.new(game: @game)
      @invitation = Current.user.invitations.answerable.find_by(game: @game) if @game
      @blocked = @game.users.where(id: Current.user.silences.blocked.select(:other_id)) if @game
    end

    def create
      @game = Game.with_code(submitted_code)
      @player = Player.new(game: @game, user: Current.user)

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
      return give_up_public_seat if @player.game.public?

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

    def link_preview
      game = Game.with_code(params[:game_code]) if action_name == "new"
      LinkPreview.new(:game, sender: game.owner, name: game.name) if game
    end

    def give_up_public_seat
      return head :not_found unless @player.user == Current.user

      session[:left_games] = [ *session[:left_games], @player.game_id ].last(REMEMBERED_GAMES)
      Matchmaking.new.give_up_seat!(@player.game, Current.user)
      redirect_to root_path, notice: t(".gave_up_seat")
    rescue ArgumentError, ActiveRecord::RecordInvalid
      redirect_to games_path, alert: failure_message
    end

    def set_player
      @player = Player.find(params[:id])
    end

    def ensure_owner
      head :forbidden unless @player.game.owner == Current.user
    end

    def ensure_game_not_started
      head :unprocessable_entity unless @player.game.pending?
    end

    def submitted_code
      value = params.require(:player).permit(:game_code)[:game_code].to_s.strip
      path = value.delete_prefix(request.base_url)
      path[%r{\A/join/([a-z0-9]{6})/?(?:[?#].*)?\z}i, 1] || value.delete("-")
    end

    def update_player_params
      params.require(:player).permit(:team)
    end
  end
end
