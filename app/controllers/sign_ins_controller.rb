class SignInsController < ApplicationController
  allow_unauthenticated_access
  rate_limit to: 20, within: 3.minutes, with: -> { redirect_to new_session_path, alert: t("rate_limited") }
  before_action :require_link
  before_action :check_where_it_was_asked

  def show
    @user = link.account || new_account
  end

  def create
    @user = link.account || new_account(name: params[:name])
    return render :show, status: :unprocessable_entity unless @user.persisted? || @user.valid?
    return refuse_link unless redeem

    terminate_session if authenticated?
    session[:return_to_after_authenticating] = link.return_to if link.return_to
    start_new_session_for @user
    keep_photo if params[:photo].present?
    redirect_to after_sign_in_url(offer_passkey: true)
  end

  private

  def link
    @sign_in_link ||= SignInLink.find_usable(params[:token])
  end

  def redeem
    SignInLink.transaction { link.redeem && (@user.persisted? || @user.save!) }
  end

  def keep_photo
    problem = Rails.error.handle(fallback: -> { :unavailable }) { :failure unless Photo.take(@user, params[:photo]) }
    flash[:alert] = t(problem, scope: "photos.create") if problem
  end

  def new_account(name: nil)
    User.new(name:, email_address: link.email_address, locale: device_locale || location_locale || accept_language_locale)
  end

  def require_link
    refuse_link unless link
  end

  def check_where_it_was_asked
    @asked_here = session[:sign_in_link_id] == link.id
    @code = link.code_from(params[:token]) unless @asked_here
  end

  def refuse_link
    redirect_to authenticated? ? root_path : new_session_path, alert: t("sign_ins.invalid")
  end

  def requested_locale
    picked = cookies[:picked_locale]
    [ picked, link&.account&.locale ].find { |locale| I18n.locale_available?(locale) } || super
  end
end
