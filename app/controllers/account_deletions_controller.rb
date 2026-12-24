class AccountDeletionsController < ApplicationController
  allow_unauthenticated_access only: %i[ new show destroy ]
  allow_suspended_access only: :create
  rate_limit to: 10, within: 3.minutes, only: %i[ show destroy ], with: -> { redirect_to after_deletion_path, alert: t("rate_limited") }
  rate_limit to: 5, within: 15.minutes, by: -> { Current.user.id }, only: :create, name: "account", with: -> { redirect_to new_account_deletion_path, alert: t("rate_limited") }
  before_action :set_deletion, only: %i[ show destroy ]

  def new
    request_authentication if params[:sign_in] && !authenticated?
  end

  def create
    if params[:by_email].blank? && identity_confirmed?(params[:password])
      delete_account(AccountDeletion.new(Current.user))
    elsif params[:by_email].blank? && Current.user.password_digest?
      redirect_to new_account_deletion_path, alert: failure_message
    else
      AccountDeletion.request(Current.user)
      redirect_to edit_account_path, notice: t(".emailed", email: Current.user.email_address)
    end
  end

  def show
  end

  def destroy
    delete_account(@deletion)
  end

  private

  def set_deletion
    @deletion = AccountDeletion.find(params[:token])
    redirect_to after_deletion_path, alert: t("account_deletions.invalid") unless @deletion
  end

  def delete_account(deletion)
    yours = authenticated? && Current.user == deletion.user
    remember_locale(deletion.user.locale || I18n.locale) if yours
    deletion.perform
    forget_this_browser if yours
    redirect_to after_deletion_path, notice: t("account_deletions.destroy.success")
  end

  def after_deletion_path
    authenticated? ? root_path : new_session_path
  end

  def forget_this_browser
    Current.session = nil
    cookies.delete(:session_id)
    cookies.delete(:passkey_device)
    reset_session
  end
end
