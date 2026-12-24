class ErrorDigestJob < ApplicationJob
  queue_as :default

  def perform
    ErrorReport.alert_about_the_rest
  end
end
