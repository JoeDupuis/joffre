require "tracing"

Rails.application.configure do
  config.x.traces.on = Rails.env.production? || ENV["TRACES"].present?
  config.x.traces.account_id = ENV["TRACES_R2_ACCOUNT_ID"]
  config.x.traces.access_key_id = ENV["TRACES_R2_ACCESS_KEY_ID"]
  config.x.traces.secret_access_key = ENV["TRACES_R2_SECRET_ACCESS_KEY"]

  config.middleware.insert_after ActionDispatch::RequestId, Tracing::Requests

  config.after_initialize do
    Rails.logger.broadcasts.each { |logger| logger.extend(Tracing::ServerLog) } if config.x.traces.on
  end
end

Tracing::Spans.subscribe
Net::HTTP.prepend(Tracing::OutsideCalls)
ActiveSupport.on_load(:active_job) { include Tracing::Jobs }
