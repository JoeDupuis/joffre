Rails.application.configure do
  config.x.vapid.public_key = ENV["VAPID_PUBLIC_KEY"].presence || Rails.application.credentials.dig(:vapid, :public_key)
  config.x.vapid.private_key = ENV["VAPID_PRIVATE_KEY"].presence || Rails.application.credentials.dig(:vapid, :private_key)
  config.x.vapid.subject = ENV["VAPID_SUBJECT"].presence || Rails.application.credentials.dig(:vapid, :subject) || "https://joffre.dupuis.io"
end
