class ErrorReportsController < ApplicationController
  before_action :require_admin

  def index
    @error_reports = ErrorReport.recent.limit(100)
    @latest_backup = DatabaseBackup.all.last
  end

  def destroy
    ErrorReport.find(params[:id]).destroy!
    redirect_to error_reports_path, notice: success_message
  end

  private

  def require_admin
    head :not_found unless Current.user.admin?
  end
end
