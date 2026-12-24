require "tracing"

Rails.application.configure do
  stored = Rails.env.production? ? credentials.r2 : nil

  config.x.traces.on = Rails.env.production? || ENV["TRACES"].present?
  config.x.traces.account_id = ENV["R2_ACCOUNT_ID"].presence || stored&.dig(:account_id)
  config.x.traces.access_key_id = ENV["R2_ACCESS_KEY_ID"].presence || stored&.dig(:access_key_id)
  config.x.traces.secret_access_key = ENV["R2_SECRET_ACCESS_KEY"].presence || stored&.dig(:secret_access_key)

  config.middleware.insert_after ActionDispatch::RequestId, Tracing::Requests
end

Tracing::Spans.subscribe
Net::HTTP.prepend(Tracing::OutsideCalls)
ActiveSupport.on_load(:active_job) { include Tracing::Jobs }
