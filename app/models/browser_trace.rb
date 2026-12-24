class BrowserTrace
  NAMES = %w[ request page visit tap freeze ].freeze
  NUMBERS = %w[ ms connect_ms wait_ms download_ms redirect_ms shown_ms ready_ms tap_ms status bytes ].freeze
  SHARED = { release: /\A[\w.-]{1,60}\z/, screen: /\A\d{1,5}x\d{1,5}( installed)?\z/, network: /\A(slow-)?[2-5]g\z/ }.freeze
  PATH = %r{\A(?:/|https?://)\S*\z}
  ACTION = /[\w.:@+-]*(?:->)?[\w-]+#\w+(?::!?\w+)*/
  TAP = /\A[a-z][\w-]*(?:#[\w-]+)?(?:\.[\w-]+)*(?: \[#{ACTION}(?:\s+#{ACTION})*\])?(?: to \S+)?(?: in form \S+)?\z/
  MOST_ROWS = 100
  LARGEST = 1.day.in_milliseconds
  PATH_PART = %r{(?<=/)[^/\s]+}
  PLAIN_PART = /\A(?:[a-z_-]{1,30}|\d{1,18})\z/

  class << self
    def record(sent, **known)
      shared = SHARED.to_h { |name, pattern| [ name, sent[name.to_s].to_s[pattern] ] }
      Array(sent["rows"]).first(MOST_ROWS).each do |row|
        next unless row.is_a?(Hash) && row["name"].in?(NAMES)

        Tracing.note("browser", row["name"], **known, **shared, **new(row).fields)
      end
    end

    def clean(text)
      Redactor.clean(text).gsub(PATH_PART) { |part| part.match?(PLAIN_PART) ? part : "[hidden]" }.truncate(200)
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
      **NUMBERS.to_h { |name| [ name.to_sym, number(name) ] }
    }
  end

  private

  def number(name)
    value = @row[name]
    value.clamp(0, LARGEST).round(1) if value.is_a?(Numeric)
  end

  def text(name, shape)
    self.class.clean(@row[name]) if @row[name].is_a?(String) && @row[name].squish.match?(shape)
  end
end
