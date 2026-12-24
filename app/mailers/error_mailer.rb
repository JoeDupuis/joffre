class ErrorMailer < ApplicationMailer
  helper :error_reports

  def alert(admin, error_report)
    @error_report = error_report
    @event = error_report.latest_event
    I18n.with_locale(admin.notification_locale) do
      mail to: admin.email_address, subject: subject_line
    end
  end

  def more(admin, count)
    I18n.with_locale(admin.notification_locale) do
      mail to: admin.email_address, subject: t("notifications.error.more", count:)
    end
  end

  private

  def subject_line
    return t("notifications.error.feedback", name: @event&.user&.name) if @error_report.feedback?

    "#{t("notifications.error.title")}: #{@error_report.error_class}"
  end
end
