class GamesController < ApplicationController
  include ConsistentReads
  include SteadyTable

  before_action :require_authentication
  rate_limit to: 30, within: 1.hour, only: :create, by: -> { Current.user.id }, if: -> { params[:friend].present? }, with: -> { redirect_to games_path, alert: t("rate_limited") }
  before_action :set_friend, only: [ :new, :create ]
  before_action :set_game, only: [ :update, :destroy ]
  read_consistently only: :index

  def index
    games = Current.user.listed_games.unfinished.to_a
    @your_turn_games = games.select { |game| game.turn_player&.user_id == Current.user.id }
    @games = @your_turn_games + (games - @your_turn_games)
    @unread = Message.unread_by(Current.user).group(:game_id).count
    @invitations = Current.user.invitations_to_answer
    list_finished_games
  end

  def new
    @game = Game.with_usual_rules(Current.user)
    @game.name = Game.suggested_name(Current.user)
  end

  def create
    @game = Game.new(game_params)
    @game.players.build(user: Current.user, owner: true, dealer: true)

    if @game.save
      invite_friend
      redirect_to @game
    else
      render :new, status: :unprocessable_entity
    end
  end

  def show
    Current.game = @game = Current.user.games.find_by(id: params[:id])
    return redirect_outsider unless @game

    return if @game.pending? || render_steady_table(@game.id) { render_to_string :show }

    redirect_to games_path, alert: failure_message
  end

  def update
    return head :not_found unless @game.players.exists?(user: Current.user, owner: true)

    @game.with_lock do
      if !@game.pending? || update_game_params[:status] != "bidding"
        head :unprocessable_entity
      elsif @game.update(status: :bidding)
        redirect_to @game, notice: success_message(@game)
      else
        redirect_to @game, alert: failure_message(@game)
      end
    end
  end

  def destroy
    return head :not_found unless @game.players.exists?(user: Current.user, owner: true)

    @game.with_lock do
      next redirect_to @game, alert: failure_message(@game) unless @game.pending?

      @game.destroy
      redirect_to games_path, notice: success_message(@game)
    end
  end

  private

  def list_finished_games
    finished = Current.user.finished_games
    @finished_count = finished.count
    @finished_unread = @unread.slice(*finished.where(id: @unread.keys).ids).values.sum
    @finished_games = finished.limit(params.permit(:finished)[:finished].to_i.clamp(0, @finished_count)).to_a
  end

  def redirect_outsider
    game = Game.find_by(id: params[:id])
    table = Current.user.public_game if game&.public?
    return redirect_to table if table
    return redirect_to root_path, notice: t("games.players.destroy.gave_up_seat") if game&.public?

    invitation = Current.user.invitations.answerable.find_by(game_id: params[:id])
    return redirect_to join_game_path(invitation.game.game_code) if invitation

    redirect_to games_path, alert: failure_message
  end

  def set_friend
    @friend = Current.user.all_friends.find { |friend| friend.id == params[:friend].to_i } if params[:friend]
  end

  def invite_friend
    return flash[:notice] = success_message(@game) unless @friend

    @game.invite!(@friend, by: Current.user)
    flash[:notice] = t(".success_with_friend", name: @friend.name)
  rescue ArgumentError, ActiveRecord::RecordInvalid
    flash[:alert] = t("games.invitations.create.failure")
  end

  def set_game
    Current.game = @game = Game.find(params[:id])
  end

  def game_params
    params.require(:game).permit(:name, *Game::RULES)
  end

  def update_game_params
    params.require(:game).permit(:status)
  end
end
