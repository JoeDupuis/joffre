class RegistrationsController < ApplicationController
  allow_unauthenticated_access only: %i[ new create ]
  rate_limit to: 10, within: 3.minutes, only: :create, with: -> { redirect_to new_registration_url, alert: t("rate_limited") }

  def new
    @user = User.new
  end

  def create
    @user = User.new(user_params.with_defaults(locale: device_locale))

    if @user.valid? && human? && @user.save
      start_new_session_for @user
      redirect_to after_authentication_url
    else
      render :new, status: :unprocessable_entity
    end
  end

  private

  def human?
    HumanCheck.passed?(params[HumanCheck::FIELD]).tap do |passed|
      @user.errors.add(:base, :human_check) unless passed
    end
  end

  def user_params
    params.require(:user).permit(:name, :email_address, :password, :password_confirmation)
  end
end
