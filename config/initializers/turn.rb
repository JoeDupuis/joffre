Rails.application.configure do
  stored = Rails.env.production? ? credentials.turn : nil

  config.x.turn.key_id = ENV["TURN_KEY_ID"].presence || stored&.dig(:key_id)
  config.x.turn.api_token = ENV["TURN_API_TOKEN"].presence || stored&.dig(:api_token)
end
