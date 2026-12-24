class PlayerReportMailer < ApplicationMailer
  def alert(admin, player_report)
    @player_report = player_report
    I18n.with_locale(admin.notification_locale) do
      mail to: admin.email_address, subject: t("notifications.player_report.title", name: player_report.reported_name)
    end
  end
end
