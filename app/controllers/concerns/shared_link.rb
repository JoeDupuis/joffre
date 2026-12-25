module SharedLink
  extend ActiveSupport::Concern

  include PasskeyCeremony

  private

  def request_authentication
    return super unless request.get? && (@link_preview = link_preview)

    session[:return_to_after_authenticating] = request.url
    render "sessions/new"
  end
end
