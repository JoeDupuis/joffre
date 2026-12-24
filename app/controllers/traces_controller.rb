class TracesController < ApplicationController
  include AdminOnly
  include ErrorKeyReading

  SIZE_LIMIT = 64.kilobytes
  MOST_DAYS = 31

  allow_unauthenticated_access only: :create
  skip_before_action :require_admin, only: :create
  skip_forgery_protection only: :create
  readable_with_error_key only: %i[index show]
  rate_limit to: 200, within: 5.minutes, only: :create, with: -> { head :too_many_requests }

  def index
    days = params.fetch(:days, 1).to_i.clamp(1, MOST_DAYS)
    wanted = days.times.map { |ago| (Time.current.utc.to_date - ago).iso8601 }

    shipped = TraceBucket.enabled? ? wanted.flat_map { |day| TraceBucket.keys(day) } : []
    waiting = TraceFile.all.select { |file| file.day.in?(wanted) }
    links = shipped.map { |key| TraceBucket.link(key) } + waiting.map { |file| trace_url(file.name) }
    render plain: links.map { |link| "#{link}\n" }.join
  end

  def show
    send_data TraceFile.find(params[:name]).read, type: "application/x-ndjson"
  end

  def create
    return head :content_too_large if request.content_length.to_i > SIZE_LIMIT
    return head :no_content unless Tracing.on?

    authenticated?
    BrowserTrace.record(
      request.request_parameters["rows"],
      user: Current.user&.id,
      device: ErrorEvent.device_from(request.user_agent)&.truncate(100),
      release: short(:release),
      screen: short(:screen),
      network: short(:network)
    )
    head :no_content
  end

  private

  def short(name)
    Redactor.utf8(params[name]).truncate(100).presence if params[name].is_a?(String)
  end
end
