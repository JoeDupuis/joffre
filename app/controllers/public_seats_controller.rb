class PublicSeatsController < ApplicationController
  include ConsistentReads

  read_consistently only: :new
  rate_limit to: 20, within: 1.minute, only: :create, by: -> { Current.user.id }, with: -> { redirect_to new_public_seat_path, alert: t("rate_limited") }

  def new
  end

  def create
    redirect_to Matchmaking.new(params[:pace]).seat!(Current.user, avoiding: session[:left_games])
  rescue ArgumentError, ActiveRecord::RecordInvalid
    redirect_to new_public_seat_path, alert: failure_message
  end
end
