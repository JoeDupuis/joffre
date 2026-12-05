module Games
  class InvitationsController < ApplicationController
    include GameScoped

    before_action :require_owner

    def create
      user = User.find_by(id: invitation_params[:user_id])
      @game.invite_friend!(user)
      redirect_to @game, notice: success_message
    rescue ArgumentError, ActiveRecord::RecordInvalid
      redirect_to @game, alert: failure_message
    end

    private

    def require_owner
      head :not_found unless @game.owner == Current.user
    end

    def invitation_params
      params.require(:invitation).permit(:user_id)
    end
  end
end
