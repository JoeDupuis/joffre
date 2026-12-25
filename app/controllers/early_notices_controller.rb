class EarlyNoticesController < ApplicationController
  def destroy
    Current.user.update_columns(early_notice_closed_at: Time.current) unless Current.user.early_notice_closed_at?
    redirect_back_or_to root_path, status: :see_other
  end
end
