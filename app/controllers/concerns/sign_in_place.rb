module SignInPlace
  extend ActiveSupport::Concern

  included do
    helper_method :place_to_return_to
  end

  private

  def remember_place
    return unless place = usable_place(params[:back])
    return redirect_to place if authenticated?

    session[:return_to_after_authenticating] = "#{request.base_url}#{place}"
  end

  def place_to_return_to
    page = session[:return_to_after_authenticating]
    URI(page).request_uri if page
  rescue URI::InvalidURIError
    nil
  end

  def usable_place(place)
    return unless place.is_a?(String) && place.start_with?("/") && url_from(place)

    URI("#{request.base_url}#{place}").request_uri
  rescue URI::InvalidURIError
    nil
  end
end
