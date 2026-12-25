class AndroidVisitsController < ApplicationController
  def create
    Current.user.update_columns(android_app_opened_at: Time.current) unless Current.user.android_app_opened_at
    head :no_content
  end

  def destroy
    return head :not_found unless Current.user.admin?

    Current.user.forget_android!
    cookies.delete(:android_invited)
    redirect_to root_path
  end
end
