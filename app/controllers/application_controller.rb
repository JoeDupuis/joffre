class ApplicationController < ActionController::Base
  include Authentication
  include MovedAddress
  include NoticeI18n
  # Only allow modern browsers supporting webp images, web push, badges, import maps, CSS nesting, and CSS :has.
  allow_browser versions: :modern

  around_action :switch_locale

  rescue_from ActionController::InvalidAuthenticityToken do |error|
    Rails.error.report(error, handled: false)
    raise error
  end

  private

  def switch_locale(&action)
    I18n.with_locale(requested_locale, &action)
  end

  def requested_locale
    saved_user_locale || device_locale || first_visit_locale || accept_language_locale || I18n.default_locale
  end

  def saved_user_locale
    return unless authenticated?

    locale = Current.user.locale
    locale if I18n.locale_available?(locale)
  end

  def device_locale
    locale = cookies[:locale]
    locale if I18n.locale_available?(locale)
  end

  def remember_locale(locale)
    cookies.permanent[:locale] = { value: locale, httponly: true, same_site: :lax }
  end

  def first_visit_locale
    location_locale unless authenticated?
  end

  def location_locale
    country = request.headers["CF-IPCountry"]
    "fr" if country == "FR" || (country == "CA" && request.headers["CF-Region-Code"] == "QC")
  end

  def accept_language_locale
    accept_language_ranges.find { |language| I18n.locale_available?(language) }
  end

  def accept_language_ranges
    ranges = request.headers["Accept-Language"].to_s.split(",").each_with_index.filter_map do |range, position|
      tag, *parameters = range.split(";").map(&:strip)
      next if tag.blank?

      quality = parameters.find { |parameter| parameter.start_with?("q=") }&.delete_prefix("q=")&.to_f || 1.0
      [ tag.split("-").first.downcase, quality, position ] if quality.positive?
    end

    ranges.sort_by { |_, quality, position| [ -quality, position ] }.map(&:first)
  end
end
