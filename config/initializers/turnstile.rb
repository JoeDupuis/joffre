Rails.application.configure do
  stored = Rails.env.production? ? credentials.turnstile : nil

  config.x.turnstile.site_key = ENV["TURNSTILE_SITE_KEY"].presence || stored&.dig(:site_key)
  config.x.turnstile.secret_key = ENV["TURNSTILE_SECRET_KEY"].presence || stored&.dig(:secret_key)
end
