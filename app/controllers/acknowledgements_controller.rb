class AcknowledgementsController < ApplicationController
  include AdminOnly

  def create
    reports = ErrorReport.where(id: params[:ids])
    place = reports.first
    reports.acknowledge(seen_until)
    redirect_to place ? helpers.reports_path_for(place) : error_reports_path, notice: success_message
  end

  private

  def seen_until
    [ Time.zone.iso8601(params[:seen_until].to_s), Time.current ].min
  rescue ArgumentError
    raise ActionController::BadRequest
  end
end
