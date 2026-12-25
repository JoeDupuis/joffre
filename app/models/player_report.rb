class PlayerReport < ApplicationRecord
  KEPT_FOR = 90.days
  DETAILS_LIMIT = 1_000
  MESSAGES_KEPT = 50

  enum :reason, { messages: 0, voice: 1, name_or_photo: 2, unfair_play: 3, something_else: 4 }, prefix: :about, scopes: false

  belongs_to :reporter, class_name: "User", optional: true
  belongs_to :reported, class_name: "User", optional: true
  belongs_to :game, optional: true

  validates :reason, presence: true
  validates :details, length: { maximum: DETAILS_LIMIT }

  before_create :keep_evidence
  after_create_commit -> { PlayerReportNotificationJob.perform_later(self) }

  scope :waiting_first, -> { order(Arel.sql("handled_at IS NOT NULL"), created_at: :desc) }

  def self.prune
    where(created_at: ...KEPT_FOR.ago).delete_all
  end

  def notify_admins
    path = Rails.application.routes.url_helpers.player_reports_path
    ErrorReport.each_admin do |admin|
      admin.push(title: I18n.t("notifications.player_report.title", name: reported_name), body: summary.truncate(150), path:, tag: "player-report-#{id}") if PushSubscription.enabled?
      PlayerReportMailer.alert(admin, self).deliver_later
    end
  end

  def summary
    [ I18n.t("player_reports.reasons.#{reason}"), details.presence ].compact.join(" · ")
  end

  private

  def keep_evidence
    self.reporter_name = reporter.name
    self.reported_name = reported.name
    self.messages = table_talk
  end

  def table_talk
    return [] unless game

    game.messages.from_people.includes(:user).order(id: :desc).limit(MESSAGES_KEPT).reverse.map do |message|
      { "user_id" => message.user_id, "name" => message.user.name, "at" => message.created_at.iso8601, "text" => message.body || I18n.t("games.messages.phrases.#{message.phrase}") }
    end
  end
end
