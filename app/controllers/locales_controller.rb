class LocalesController < ApplicationController
  allow_unauthenticated_access

  def update
    if save_locale(params[:locale].to_s)
      redirect_back_or_to root_path
    else
      redirect_back_or_to root_path, alert: failure_message
    end
  end

  private

  def save_locale(locale)
    return false unless I18n.locale_available?(locale)
    return false if authenticated? && !Current.user.update(locale:)

    cookies[:picked_locale] = { value: locale, expires: 10.minutes, httponly: true, same_site: :lax } unless authenticated?
    remember_locale(locale)
  end
end
