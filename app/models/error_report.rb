class ErrorReport < ApplicationRecord
  KEPT_FOR = 30.days
  NOTIFY_AGAIN_AFTER = 1.day
  BACKTRACE_LINES = 30

  validates :fingerprint, :error_class, :last_occurred_at, presence: true

  scope :recent, -> { order(last_occurred_at: :desc) }

  UNEXPECTED = %w[ ActiveRecord::RecordInvalid ActiveRecord::RecordNotSaved ].freeze

  def self.expected?(error)
    UNEXPECTED.exclude?(error.class.name) && ActionDispatch::ExceptionWrapper.status_code_for_exception(error.class.name) < 500
  end

  def self.record(error, source: nil, request: true)
    return if request && expected?(error)

    backtrace = Rails.backtrace_cleaner.clean(error.backtrace.to_a).presence || error.backtrace.to_a
    report = create_or_find_by!(fingerprint: Digest::SHA256.hexdigest([ error.class.name, backtrace.first ].join("|"))) do |new_report|
      new_report.error_class = error.class.name
      new_report.last_occurred_at = Time.current
    end
    report.occurred!(message: error.message.to_s.dup.force_encoding(Encoding::UTF_8).scrub.truncate(1_000), backtrace: backtrace.first(BACKTRACE_LINES).join("\n"), source:)
    report
  end

  def self.prune
    where(last_occurred_at: ...KEPT_FOR.ago).delete_all
  end

  def occurred!(message:, backtrace:, source:)
    notify = occurrences.zero? || last_occurred_at < NOTIFY_AGAIN_AFTER.ago
    update!(message:, backtrace:, source:, occurrences: occurrences + 1, last_occurred_at: Time.current)
    ErrorNotificationJob.perform_later(self) if notify
  end

  def notify_admins
    User.where(admin: true).find_each do |admin|
      notification = I18n.with_locale(admin.notification_locale) do
        {
          title: I18n.t("notifications.error.title"),
          body: "#{error_class}: #{message}".truncate(150),
          path: Rails.application.routes.url_helpers.error_reports_path,
          tag: "error-#{id}"
        }
      end
      admin.push(**notification)
    end
  end
end
