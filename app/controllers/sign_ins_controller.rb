class SignInsController < ApplicationController
  allow_unauthenticated_access
  rate_limit to: 20, within: 3.minutes, with: -> { redirect_to new_session_path, alert: t("rate_limited") }
  before_action :require_link

  def show
    @user = link.user
  end

  def create
    return refuse_link unless link.redeem

    user = link.user
    terminate_session if authenticated?
    start_new_session_for user
    redirect_to new_passkey_path
  end

  private

  def link
    @sign_in_link ||= SignInLink.find_usable(params[:token])
  end

  def require_link
    refuse_link unless link
  end

  def refuse_link
    redirect_to authenticated? ? root_path : new_session_path, alert: t("sign_ins.invalid")
  end

  def requested_locale
    picked = cookies[:picked_locale]
    [ picked, link&.user&.locale ].find { |locale| I18n.locale_available?(locale) } || super
  end
end
