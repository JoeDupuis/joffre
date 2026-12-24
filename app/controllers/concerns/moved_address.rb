module MovedAddress
  extend ActiveSupport::Concern

  ANDROID_WEB_VIEW = "; wv)"

  included do
    prepend_before_action :go_to_new_address, if: :opened_at_old_address?
  end

  private

  def opened_at_old_address?
    request.host == Rails.configuration.x.old_host && request.get? && request.format.html? && opening_a_page?
  end

  def opening_a_page?
    [ nil, "navigate" ].include?(request.headers["Sec-Fetch-Mode"]) && request.user_agent.to_s.exclude?(ANDROID_WEB_VIEW)
  end

  def go_to_new_address
    response.headers["Cache-Control"] = "no-store"
    redirect_to "https://#{Rails.configuration.x.host}#{new_place}", allow_other_host: true
  end

  def new_place
    return request.fullpath unless authenticated?

    arrival_path(token: Arrival.issue(Current.session, path: request.fullpath, passkey: cookies[:passkey_device].present?))
  end
end
