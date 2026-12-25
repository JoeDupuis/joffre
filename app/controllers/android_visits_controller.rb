class AndroidVisitsController < ApplicationController
  def create
    Current.user.update_columns(android_app_opened_at: Time.current) unless Current.user.android_app_opened_at
    head :no_content
  end
end
