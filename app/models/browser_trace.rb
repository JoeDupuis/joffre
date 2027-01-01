class BrowserTrace
  TIMINGS = [ "request", "page", "visit", "slow tap", "freeze", "path check" ].freeze
  EVENTS = [
    "tap", "form sent", "console", "error", "message", "request failed", "left the app", "came back", "offline", "back online", "reopened page renewed",
    "passkey unavailable", "passkey asked", "passkey given", "passkey not used", "passkey picked from suggestions", "passkey suggestion ended",
    "microphone refused", "call joined", "call ended", "voice setup failed", "voice blocked", "voice connected", "voice disconnected", "voice failed",
    "notifications granted", "notifications denied", "notifications default",
    "app notifications granted", "app notifications denied", "app notifications default", "share ended", "copy failed"
  ].freeze
  NAMES = (TIMINGS + EVENTS).freeze
  NUMBERS = %w[ ms connect_ms wait_ms download_ms redirect_ms shown_ms ready_ms tap_ms edge_ms origin_ms city_ms server_ms status bytes ].freeze
  SHARED = { visit: Tracing::ID, release: /\A[\w.-]{1,60}\z/, screen: /\A\d{1,5}x\d{1,5}( installed)?\z/, network: /\A(slow-)?[2-5]g\z/ }.freeze
  PATH = %r{\A(?:/|https?://)\S*\z}
  ACTION = /[\w.:@+-]*(?:->)?[\w-]+#\w+(?::!?\w+)*/
  TAP = /\A[a-z][\w-]*(?:#[\w-]+)?(?:\.[\w-]+)*(?: \[#{ACTION}(?:\s+#{ACTION})*\])?(?: to \S+)?(?: in form \S+)?\z/
  ERROR = /\A[A-Z][\w ]{0,59}\z/
  LEVEL = /\A(?:debug|log|info|warn|error)\z/
  PLACE = /\A[\w.-]{1,60}\.js:\d{1,7}:\d{1,7}\z/
  BOT = /bot\b|crawl|spider|preview|lighthouse/i
  MOST_ROWS = 100
  MOST_VISITOR_ROWS = 25
  LARGEST = 1.day.in_milliseconds

  class << self
    def record(sent, user:, user_agent:)
      return if user.nil? && user_agent.to_s.match?(BOT)

      device = Device.new(user_agent).description
      shared = SHARED.to_h { |name, pattern| [ name, sent[name.to_s].to_s[pattern] ] }
      Array(sent["rows"]).first(user ? MOST_ROWS : MOST_VISITOR_ROWS).each do |row|
        next unless row.is_a?(Hash) && row["name"].in?(NAMES)

        Tracing.note("browser", row["name"], user: (user if row["player"] == user), device:, **shared, **new(row).fields)
      end
    end

    def clean(text)
      Redactor.clean_path(text).truncate(200)
    end

    def clean_words(text)
      Redactor.clean_words(text.first(1000)).truncate(200)
    end
  end

  def initialize(row)
    @row = row
  end

  def fields
    {
      time: (number("ago") || 0).fdiv(1000).seconds.ago,
      id: @row["id"].to_s[Tracing::ID],
      path: text("path", PATH),
      game: Tracing.game_in(@row["path"]),
      tap: text("tap", TAP),
      error: matching("error", ERROR),
      level: matching("level", LEVEL),
      place: matching("place", PLACE),
      **words,
      **NUMBERS.to_h { |name| [ name.to_sym, number(name) ] }
    }
  end

  private

  def words
    detail = @row["detail"]
    return {} unless detail.is_a?(String) && detail.present?
    return { message: ShownMessage.key_of(Redactor.utf8(detail)) } if @row["name"] == "message"

    { detail: self.class.clean_words(Redactor.utf8(detail)) }
  end

  def matching(name, shape)
    @row[name].to_s[shape]
  end

  def number(name)
    value = @row[name]
    value.clamp(0, LARGEST).round(1) if value.is_a?(Numeric)
  end

  def text(name, shape)
    self.class.clean(@row[name]) if @row[name].is_a?(String) && @row[name].squish.match?(shape)
  end
end
