class EmailChangesController < ApplicationController
  allow_unauthenticated_access
  rate_limit to: 20, within: 3.minutes, with: -> { redirect_to root_path, alert: t("rate_limited") }
  before_action :set_change

  def show
  end

  def create
    if @change.confirm
      redirect_to after_change_path, notice: success_message
    else
      redirect_to after_change_path, alert: failure_message
    end
  end

  private

  def set_change
    @change = EmailChange.find(params[:token])
    redirect_to after_change_path, alert: t("email_changes.invalid") unless @change
  end

  def after_change_path
    authenticated? ? edit_account_path : new_session_path
  end
end
