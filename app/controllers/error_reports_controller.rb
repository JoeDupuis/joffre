class ErrorReportsController < ApplicationController
  include AdminOnly

  READING = -> { action_name.in?(%w[ index show ]) && request.format.json? && error_key? }

  skip_before_action :require_authentication, if: READING
  skip_before_action :require_admin, if: READING

  def index
    @error_reports = ErrorReport.recent.limit(100)
    @latest_backup = DatabaseBackup.all.last
  end

  def show
    @error_report = ErrorReport.find(params[:id])
    @events = @error_report.events.recent.includes(:user, :game)
  end

  def destroy
    report = ErrorReport.find(params[:id]).destroy!
    redirect_to helpers.reports_path_for(report), notice: report.written? ? t("player_comments.removed") : success_message
  end

  private

  def error_key?
    @error_key ||= authenticate_with_http_token { |key, _| User.with_error_key(key).present? }
  end
end
