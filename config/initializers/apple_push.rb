Rails.application.configure do
  config.x.apple_push.signing_key = ENV["APPLE_PUSH_KEY"].presence || Rails.application.credentials.dig(:apple_push, :signing_key)
  config.x.apple_push.key_id = ENV["APPLE_PUSH_KEY_ID"].presence || Rails.application.credentials.dig(:apple_push, :key_id)
  config.x.apple_push.team_id = ENV["APPLE_PUSH_TEAM_ID"].presence || Rails.application.credentials.dig(:apple_push, :team_id)
end
