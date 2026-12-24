class PhotosController < ApplicationController
  rate_limit to: 20, within: 3.minutes, only: :create, with: -> { redirect_to settings_path, alert: t("rate_limited") }

  def show
    user = User.find_by!(photo_key: params[:key])
    expires_in 1.year, immutable: true
    send_data user.photo.image, type: "image/jpeg", disposition: "inline"
  end

  def create
    if Photo.take(Current.user, params[:photo])
      redirect_to settings_path, notice: success_message
    else
      redirect_to settings_path, alert: failure_message
    end
  rescue Photo::Squarer::Unavailable => error
    Rails.error.report(error, handled: true)
    redirect_to settings_path, alert: t(".unavailable")
  end

  def destroy
    Photo.remove(Current.user)
    redirect_to settings_path, notice: success_message
  end

  private

  def request_authentication
    action_name == "show" ? head(:unauthorized) : super
  end
end
