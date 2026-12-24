class ErrorReportsController < ApplicationController
  include AdminOnly
  include ErrorKeyReading

  readable_with_error_key only: %i[index show], format: :json

  def index
    @error_reports = ErrorReport.recent.limit(100)
    @latest_backup = DatabaseBackup.all.last
  end

  def show
    @error_report = ErrorReport.find(params[:id])
    @events = @error_report.events.recent.includes(:user, :game)
  end

  def destroy
    ErrorReport.find(params[:id]).destroy!
    redirect_to error_reports_path, notice: success_message
  end
end
