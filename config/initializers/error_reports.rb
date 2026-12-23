Rails.application.config.after_initialize do
  Rails.error.subscribe(ErrorReportSubscriber.new) if Rails.env.production?
end
