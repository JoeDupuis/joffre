class PlayerReportsController < ApplicationController
  include AdminOnly

  def index
    @player_reports = PlayerReport.waiting_first.includes(:reported, :game).limit(100)
    @suspended = User.suspended.order(suspended_at: :desc)
  end

  def update
    PlayerReport.find(params[:id]).update!(handled_at: params[:handled] == "true" ? Time.current : nil)
    redirect_to player_reports_path, notice: success_message
  end
end
