class AccountsController < ApplicationController
  rate_limit to: 10, within: 3.minutes, only: :update, with: -> { redirect_to edit_account_path, alert: t("rate_limited") }

  before_action :set_user

  def edit
  end

  def update
    @user.assign_attributes(account_params)
    confirmed = !sensitive_change? || identity_confirmed?(params[:user][:current_password])

    if @user.valid? && confirmed
      hold_email_change
      @user.save!
      @user.sessions.where.not(id: Current.session.id).destroy_all if @user.saved_change_to_password_digest?
      redirect_to edit_account_path, notice: @new_email_address ? t("accounts.update.confirm_email", email: @new_email_address) : success_message
    else
      @user.errors.add(:base, Current.user.password_digest? ? :current_password : :sign_in_again) unless confirmed
      render :edit, status: :unprocessable_entity
    end
  end

  private

  def set_user
    @user = User.find(Current.user.id)
  end

  def hold_email_change
    return unless @user.email_address_changed?

    @new_email_address = @user.email_address
    @user.restore_attributes([ "email_address" ])
    EmailChange.request(@user, @new_email_address)
  end

  def sensitive_change?
    @user.email_address_changed? || @user.password_digest_changed?
  end

  def account_params
    params.require(:user).permit(:name, :email_address, :password, :password_confirmation).tap do |permitted|
      permitted.extract!(:password, :password_confirmation) if permitted[:password].blank?
    end
  end
end
