class ErrorKeysController < ApplicationController
  include AdminOnly

  def create
    flash[:error_key] = Current.user.new_error_key!
    redirect_to error_reports_path
  end

  def destroy
    Current.user.update!(error_key_digest: nil)
    redirect_to error_reports_path, notice: success_message
  end
end
