module Authentication
  extend ActiveSupport::Concern

  included do
    before_action :require_authentication
    helper_method :authenticated?
    class_attribute :suspended_access, default: [], instance_predicate: false
  end

  class_methods do
    def allow_unauthenticated_access(**options)
      skip_before_action :require_authentication, **options
    end

    def allow_suspended_access(only: nil)
      self.suspended_access = only ? Array(only).map(&:to_s) : :all
    end
  end

  private
    def authenticated?
      resume_session
    end

    def require_authentication
      return request_authentication unless resume_session
      return turn_away if Current.user.suspended? && !open_to_suspended?

      Current.user.active!(VisitPlace.of(request))
      keep_signed_in
    end

    def open_to_suspended?
      suspended_access == :all || suspended_access.include?(action_name)
    end

    def turn_away
      flash.keep
      redirect_to suspended_account_path
    end

    def keep_signed_in
      remember_session(Current.session) if Current.session.renew(Device.agent_of(request))
    end

    def remember_session(session)
      cookies.signed.permanent[:session_id] = { value: session.id, httponly: true, same_site: :lax }
    end

    def resume_session
      Current.session ||= find_session_by_cookie
    end

    def find_session_by_cookie
      Session.find_by(id: cookies.signed[:session_id]) if cookies.signed[:session_id]
    end

    def request_authentication
      session[:return_to_after_authenticating] = request.url
      redirect_to new_session_path(back: (request.fullpath if request.get? && request.format.html? && request.path != root_path))
    end

    def after_authentication_url
      session.delete(:return_to_after_authenticating) || root_url
    end

    def after_sign_in_url(offer_passkey:)
      destination = after_authentication_url
      return destination unless offer_passkey && params[:offer_passkey] == "1"

      session[:after_passkey_offer] = destination
      new_passkey_path(offer: 1)
    end

    def identity_confirmed?(password)
      Current.user.password_digest? ? Current.user.authenticate(password.to_s) : Current.session.fresh?
    end

    def start_new_session_for(user)
      user.update(locale: cookies[:picked_locale]) if cookies[:picked_locale]
      cookies.delete(:picked_locale)
      user.sessions.create!(user_agent: Device.agent_of(request), ip_address: request.remote_ip).tap do |session|
        Current.session = session
        remember_session(session)
      end
    end

    def terminate_session
      user = Current.user
      remember_locale(user.locale || I18n.locale)
      Current.session.destroy
      cookies.delete(:session_id)
      ActionCable.server.remote_connections.where(current_user: user).disconnect
    end
end
