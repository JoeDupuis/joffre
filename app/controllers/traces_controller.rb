class TracesController < ApplicationController
  SIZE_LIMIT = 64.kilobytes
  SIGNED_OUT_SIZE_LIMIT = 32.kilobytes

  wrap_parameters false
  allow_unauthenticated_access
  skip_forgery_protection
  before_action :require_json
  before_action :authenticated?
  rate_limit to: 60, within: 5.minutes, by: -> { Current.user.id }, with: -> { head :too_many_requests }, if: -> { Current.user }, name: "player"
  rate_limit to: 40, within: 5.minutes, by: -> { visitor_network }, with: -> { head :too_many_requests }, unless: -> { Current.user }, name: "visitor"

  def create
    return head :content_too_large if request.content_length.to_i > (Current.user ? SIZE_LIMIT : SIGNED_OUT_SIZE_LIMIT)

    BrowserTrace.record(request.request_parameters, user: Current.user&.id, user_agent: Device.agent_of(request))
    head :no_content
  end

  private

  def visitor_network
    address = IPAddr.new(request.remote_ip)
    address.ipv6? ? address.mask(64).to_s : address.to_s
  end

  def require_json
    head :unsupported_media_type unless request.content_mime_type == :json
  end
end
