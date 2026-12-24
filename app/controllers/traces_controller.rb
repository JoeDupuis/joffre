class TracesController < ApplicationController
  SIZE_LIMIT = 64.kilobytes

  wrap_parameters false
  allow_unauthenticated_access
  skip_forgery_protection
  before_action :require_player
  rate_limit to: 60, within: 5.minutes, by: -> { Current.user.id }, with: -> { head :too_many_requests }

  def create
    return head :content_too_large if request.content_length.to_i > SIZE_LIMIT

    BrowserTrace.record(request.request_parameters, user: Current.user.id, device: ErrorEvent.device_from(request.user_agent))
    head :no_content
  end

  private

  def require_player
    head :unauthorized unless authenticated?
  end
end
