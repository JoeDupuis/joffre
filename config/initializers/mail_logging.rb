Rails.application.config.to_prepare do
  ActionMailer::MailDeliveryJob.log_arguments = false
end
