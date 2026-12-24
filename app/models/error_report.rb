class ErrorReport < ApplicationRecord
  KEPT_FOR = 30.days
  NOTIFY_AGAIN_AFTER = 1.day
  ALERTS_PER_HOUR = { "server" => 10, "browser" => 10, "visitor" => 3 }.freeze
  BACKTRACE_LINES = 30
  MESSAGE_LIMIT = 1_000

  UNEXPECTED = %w[ ActiveRecord::RecordInvalid ActiveRecord::RecordNotSaved ActionController::InvalidAuthenticityToken ].freeze

  enum :kind, { server: 0, browser: 1, feedback: 2, visitor: 3 }

  has_many :events, class_name: "ErrorEvent", dependent: :delete_all

  validates :fingerprint, :error_class, :last_occurred_at, presence: true

  scope :recent, -> { order(last_occurred_at: :desc) }

  class << self
    def expected?(error)
      UNEXPECTED.exclude?(error.class.name) && ActionDispatch::ExceptionWrapper.status_code_for_exception(error.class.name) < 500
    end

    def record(error, source: nil, request: true, **context)
      return if request && expected?(error)

      backtrace = Rails.backtrace_cleaner.clean(error.backtrace.to_a).presence || error.backtrace.to_a
      track(:server, [ error.class.name, backtrace.first ], error_class: error.class.name, message: error.message, backtrace: Redactor.utf8(backtrace.first(BACKTRACE_LINES).join("\n")), source:, **context)
    end

    def record_from_browser(name:, message: nil, stack: nil, request_id: nil, **context)
      return if request_id.present? && add_steps(request_id, **context)

      stack = readable_stack(stack)
      name = Redactor.clean(name).truncate(100).presence || "Error"
      message = Redactor.clean(message)
      kind = context[:user] ? :browser : :visitor
      track(kind, [ kind, name, message.gsub(/\d+/, "#").first(200), stack[%r{[\w/.-]+\.js}] ], error_class: name, message:, backtrace: stack, request_id:, **context)
    end

    def record_feedback(message, **context)
      track(:feedback, [ SecureRandom.uuid ], error_class: "Feedback", message:, **context)
    end

    def alert_about_the_rest
      count = where(alerted_at: nil).update_all(alerted_at: Time.current)
      return if count.zero?

      path = Rails.application.routes.url_helpers.error_reports_path
      each_admin do |admin|
        admin.push(title: I18n.t("notifications.error.more", count:), body: I18n.t("notifications.error.more_body"), path:, tag: "errors") if PushSubscription.enabled?
        ErrorMailer.more(admin, count).deliver_later
      end
    end

    def each_admin
      User.where(admin: true).find_each do |admin|
        I18n.with_locale(admin.notification_locale) { yield admin }
      end
    end

    def prune
      where(last_occurred_at: ...KEPT_FOR.ago).delete_all
      ErrorEvent.where(created_at: ...KEPT_FOR.ago).delete_all
    end

    private

    def track(kind, key, error_class:, message: nil, backtrace: nil, source: nil, steps: [], **context)
      report = create_or_find_by!(fingerprint: Digest::SHA256.hexdigest(key.join("|"))) do |new_report|
        new_report.kind = kind
        new_report.error_class = error_class
        new_report.last_occurred_at = Time.current
      end
      message = Redactor.clean(message).truncate(MESSAGE_LIMIT) unless kind == :feedback
      event = report.events.create!(message:, backtrace:, steps: ErrorEvent.steps_from(steps), **context)
      report.occurred!(message:, backtrace:, source:)
      event.copy_to_bucket
      report
    end

    def add_steps(request_id, user: nil, steps: [], screen: nil, **)
      event = ErrorEvent.find_by(request_id:, user:)
      event&.update!(steps: ErrorEvent.steps_from(steps), screen:)
      event&.copy_to_bucket
      event
    end

    def readable_stack(stack)
      Redactor.clean(stack.to_s.first(20_000).gsub(%r{https?://[^/\s)]+/(?:assets/)?}, "").gsub(/-\h{8}(?=\.js)/, ""))
        .lines.first(BACKTRACE_LINES).map { |line| line.strip.truncate(300) }.join("\n")
    end
  end

  def occurred!(message:, backtrace:, source:)
    alert = (alerted_at.nil? || alerted_at < NOTIFY_AGAIN_AFTER.ago) && !too_many_alerts?
    update!(message:, backtrace:, source:, occurrences: occurrences + 1, last_occurred_at: Time.current, alerted_at: alert ? Time.current : alerted_at)
    ErrorNotificationJob.perform_later(self) if alert
  end

  def latest_event
    events.recent.first
  end

  def players
    User.where(id: events.select(:user_id)).order(:name)
  end

  def notify_admins
    who = latest_event&.user&.name
    path = Rails.application.routes.url_helpers.error_report_path(self)
    self.class.each_admin do |admin|
      title = feedback? ? I18n.t("notifications.error.feedback", name: who) : I18n.t("notifications.error.title")
      body = feedback? ? message.presence || I18n.t("error_reports.no_words") : [ who, "#{error_class}: #{message}" ].compact.join(" · ")
      admin.push(title:, body: body.truncate(150), path:, tag: "error-#{id}") if PushSubscription.enabled?
      ErrorMailer.alert(admin, self).deliver_later
    end
  end

  private

  def too_many_alerts?
    limit = ALERTS_PER_HOUR[kind]
    limit && self.class.where(kind:, alerted_at: 1.hour.ago..).count >= limit
  end
end
