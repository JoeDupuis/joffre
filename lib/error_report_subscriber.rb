class ErrorReportSubscriber
  def report(error, handled:, severity:, context:, source: nil)
    return if Thread.current[:recording_error_report]

    Thread.current[:recording_error_report] = true
    controller, job = context.values_at(:controller, :job)
    source = "#{controller.class.name}##{controller.action_name}" if controller
    source = job.class.name if job
    ErrorReport.record(error, source:, request: job.nil?)
  rescue StandardError => failure
    Rails.logger.error("Could not record #{error.class}: #{failure.class} #{failure.message}")
  ensure
    Thread.current[:recording_error_report] = false
  end
end
