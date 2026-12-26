class SessionsController < ApplicationController
  include PasskeyCeremony
  include SignInPlace

  allow_unauthenticated_access only: %i[ new password create ]
  allow_suspended_access only: :destroy
  rate_limit to: 10, within: 3.minutes, only: :create, with: -> { redirect_to password_session_url, alert: t("rate_limited") }

  before_action :remember_place, only: %i[ new password ]

  def new
  end

  def password
  end

  def create
    if user = User.authenticate_by(params.permit(:email_address, :password))
      start_new_session_for user
      redirect_to after_sign_in_url(offer_passkey: user.passkeys.at(request.host).none?)
    else
      redirect_to password_session_path(back: place_to_return_to), alert: failure_message
    end
  end

  def destroy
    terminate_session
    destination = request.local? && User.local_player ? root_path : new_session_path
    redirect_to destination, notice: success_message
  end
end
