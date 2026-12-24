module Games
  class InvitationsController < ApplicationController
    include GameScoped

    rate_limit to: 30, within: 1.hour, only: :create, by: -> { Current.user.id }, with: -> { redirect_to @game, alert: t("rate_limited") }

    before_action :require_player, only: [ :new, :create ]

    def new
      return redirect_to @game if @game.public? || !@game.pending?

      @team = params[:team].presence
      @seating = @game.seating
      @friends = Current.user.all_friends.sort_by { |friend| friend.name.downcase }
      @invitations = @game.invitations.index_by(&:user_id)
      @played_with = Current.user.played_with.limit(FriendshipsController::PLAYED_WITH_SHOWN)
    end

    def create
      friend = User.find_by(id: invitation_params[:user_id])
      @game.invite!(friend, by: Current.user, team: invitation_params[:team].to_i)
      redirect_to next_step, notice: t(".success", name: friend.name)
    rescue ArgumentError, ActiveRecord::RecordInvalid
      redirect_to @game, alert: failure_message
    end

    def update
      return redirect_to @game if Current.player

      @game.accept_invitation!(Current.user)
      redirect_to @game, notice: success_message
    rescue ArgumentError, ActiveRecord::RecordInvalid
      redirect_to games_path, alert: failure_message
    end

    def destroy
      invitation = @game.invitations.find_by(id: params[:id])
      return redirect_to Current.player ? @game : games_path, alert: failure_message unless invitation

      if invitation.user == Current.user
        invitation.declined!
        redirect_to root_path, notice: t(".declined")
      elsif invitation.managed_by?(Current.user)
        invitation.destroy!
        redirect_to Current.player ? @game : games_path, notice: success_message
      else
        head :not_found
      end
    end

    private

    def require_player
      head :not_found unless Current.player
    end

    def next_step
      invitation_params[:team].blank? && @game.seating.free.positive? ? new_game_invitation_path(@game) : @game
    end

    def invitation_params
      params.require(:invitation).permit(:user_id, :team)
    end
  end
end
