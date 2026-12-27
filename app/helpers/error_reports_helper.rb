module ErrorReportsHelper
  def error_title(report)
    report.written? ? t("error_reports.#{report.kind}") : report.error_class
  end

  def error_message(report)
    report.message.presence || (t("error_reports.no_words") if report.written?)
  end

  def with_new_count(label, reports)
    count = reports.unseen.count
    count.zero? ? label : safe_join([ label, tag.span(count, class: "count-badge", title: t("error_reports.lists.new")) ])
  end

  def reports_path_for(report)
    report.written? ? player_comments_path : error_reports_path
  end

  def error_facts(report, event)
    return [ report.source ].compact_blank unless event

    [
      event.user ? t("error_reports.player", name: event.user.name) : t("error_reports.signed_out"),
      (t("error_reports.game", name: event.game.name, id: event.game.id) if event.game),
      (t("games.table.screen", code: event.screen_code) if event.screen_code),
      (t("error_reports.page", page: event.page) if event.page.present?),
      (t("error_reports.device", device: [ event.device, event.screen.presence ].compact.join(", ")) if event.device),
      (t("error_reports.release", release: event.release.first(8)) if event.release.present?),
      report.source.presence
    ].compact
  end
end
