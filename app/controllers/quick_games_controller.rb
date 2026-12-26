class QuickGamesController < ApplicationController
  prepend_before_action :sign_in_local_player, if: -> { request.local? && params[:local] == "1" && !authenticated? }

  def create
    redirect_to Game.start_with_bots!(Current.user), status: :see_other
  rescue ActiveRecord::RecordInvalid
    redirect_to root_path, alert: failure_message, status: :see_other
  end

  private

  def sign_in_local_player
    return unless user = User.local_player

    user.update!(locale: requested_locale)
    start_new_session_for user
    session.delete(:return_to_after_authenticating)
  end
end
