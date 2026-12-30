module BrowserSession
  extend ActiveSupport::Concern

  COOKIE = :browser_session
  REFUSED = "X-Joffre-Page-Outdated"
  FORMER_TOKEN_COOKIE = :forgery_token

  included do
    helper_method :browser_session
    prepend_before_action :take_back_forgery_token

    rescue_from ActionController::InvalidAuthenticityToken do |error|
      Rails.error.report(error, handled: false)
      request.session_options[:skip] = true
      response.headers[REFUSED] = "1"
      render file: Rails.public_path.join("422.html"), layout: false, content_type: "text/html", status: :unprocessable_entity
    end
  end

  private

  def browser_session
    cookies.delete(FORMER_TOKEN_COOKIE) if cookies.key?(FORMER_TOKEN_COOKIE)
    cookies[COOKIE].presence || SecureRandom.hex(8).tap { |id| cookies[COOKIE] = { value: id, same_site: :lax } }
  end

  def take_back_forgery_token
    token = cookies.encrypted[FORMER_TOKEN_COOKIE]
    session[:_csrf_token] = token if token.present?
  end
end
