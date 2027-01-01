class TimeZonesController < ApplicationController
  def update
    zone = params[:time_zone].to_s
    return redirect_back_or_to settings_path, alert: failure_message unless User::TIME_ZONES.include?(zone)

    Current.user.update_columns(time_zone: zone)
    redirect_back_or_to settings_path
  end
end
