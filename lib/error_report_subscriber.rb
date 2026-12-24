class ErrorReportSubscriber
  def report(error, handled:, severity:, context:, source: nil)
    return if Thread.current[:recording_error_report]

    Thread.current[:recording_error_report] = true
    controller, job = context.values_at(:controller, :job)
    details = context.slice(:user, :game)
    source = context[:source] || source

    if controller
      source = "#{controller.class.name}##{controller.action_name}"
      details = ErrorEvent.context_of(controller.request, user_of(controller))
      return if error.is_a?(ActionController::InvalidAuthenticityToken) && details[:user].nil?
    elsif job
      source = job.class.name
      details = { game: job.arguments.grep(Game).first }
    end

    ErrorReport.record(error, source:, request: job.nil?, **details)
  rescue StandardError => failure
    Rails.logger.error("Could not record #{error.class}: #{failure.class} #{failure.message}")
  ensure
    Thread.current[:recording_error_report] = false
  end

  private

  def user_of(controller)
    controller.send(:authenticated?) if controller.is_a?(ApplicationController)
    Current.user
  end
end
