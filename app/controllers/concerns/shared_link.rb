module SharedLink
  extend ActiveSupport::Concern

  include PasskeyCeremony
  include SignInPlace

  private

  def request_authentication
    return super unless request.get? && (@link_preview = link_preview)

    session[:return_to_after_authenticating] = request.url
    switch_locale { render "sessions/new" }
  end
end
