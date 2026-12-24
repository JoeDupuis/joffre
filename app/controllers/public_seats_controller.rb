class PublicSeatsController < ApplicationController
  rate_limit to: 20, within: 1.minute, by: -> { Current.user.id }, with: -> { redirect_to root_path, alert: t("rate_limited") }

  def create
    redirect_to Matchmaking.new(params[:pace]).seat!(Current.user, avoiding: session[:left_games])
  rescue ArgumentError, ActiveRecord::RecordInvalid
    redirect_to root_path, alert: failure_message
  end
end
