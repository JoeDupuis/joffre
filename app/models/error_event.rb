class ErrorEvent < ApplicationRecord
  KEPT = 50
  MOST_STEPS = 30
  GAME_PAGE = %r{/games/(\d+)}

  belongs_to :error_report
  belongs_to :user, optional: true
  belongs_to :game, optional: true

  scope :recent, -> { order(id: :desc) }

  normalizes :page, with: ->(page) { Redactor.clean(page).truncate(200) }
  normalizes :user_agent, with: ->(agent) { Redactor.utf8(agent).truncate(300) }
  normalizes :screen, :release, :request_id, with: ->(text) { Redactor.utf8(text).truncate(100) }

  after_create :drop_oldest

  def self.context_of(request, user)
    { user:, game: game_on(request.path, user), page: "#{request.request_method} #{request.path}", user_agent: request.user_agent, request_id: request.request_id, release: Rails.configuration.x.release }
  end

  def self.game_on(page, user)
    user&.games&.find_by(id: page.to_s[GAME_PAGE, 1])
  end

  def self.steps_from(steps)
    Array(steps).last(MOST_STEPS).filter_map do |step|
      ago, text = step
      [ seconds(ago), Redactor.clean(text).truncate(200) ] if text.is_a?(String)
    end
  end

  def self.seconds(value)
    value.to_s.to_i.clamp(0, 1.week.to_i)
  end

  def device
    self.class.device_from(user_agent) || user_agent.presence
  end

  BROWSERS = { "Messenger" => %r{FBAN/Messenger|MESSENGER|Orca-Android}, "Instagram" => /Instagram/, "Facebook" => /FBAN|FBAV|FB_IAB/, "Samsung Internet" => %r{SamsungBrowser/(\d+)}, "Edge" => %r{Edg\w*/(\d+)}, "Firefox" => %r{(?:Firefox|FxiOS)/(\d+)}, "Chrome" => %r{(?:Chrome|CriOS)/(\d+)}, "Safari" => %r{Version/([\d.]+).*Safari} }.freeze

  def self.device_from(user_agent)
    [ Passkey.device_name(user_agent), browser_from(user_agent) ].compact.join(", ").presence
  end

  def self.browser_from(user_agent)
    BROWSERS.each { |name, pattern| return [ name, $1 ].compact.join(" ") if user_agent =~ pattern }
    nil
  end
  private_class_method :browser_from

  def copy_to_bucket
    Tracing.keep("errors") { row_for_bucket }
  end

  private

  def row_for_bucket
    report = error_report
    table, _, move = ScreenCode.read(screen_code)&.rpartition("-") if screen_code.present?
    {
      time: created_at.utc.iso8601(3),
      release: release.presence,
      report: report.id,
      event: id,
      kind: report.kind,
      name: report.server? ? report.error_class : Redactor.clean_report(report.error_class),
      message: report.written? ? "[hidden]" : Redactor.clean_report(message),
      source: report.source,
      occurrences: report.occurrences,
      user: user_id,
      game: game_id,
      screen_code:,
      table:,
      move: move&.to_i,
      page: Redactor.clean_path(page),
      device:,
      user_agent:,
      screen:,
      id: request_id,
      backtrace: Redactor.clean_report(backtrace).lines(chomp: true),
      steps: steps.to_a.map { |ago, text| { ago:, text: Redactor.clean_report(text) } }
    }.compact_blank
  end

  def drop_oldest
    newest = error_report.events.recent.limit(KEPT).pluck(:id)
    error_report.events.where(id: ...newest.last).delete_all if newest.size == KEPT
  end
end
