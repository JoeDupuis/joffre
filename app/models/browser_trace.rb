class BrowserTrace
  NAMES = %w[ request page visit tap freeze ].freeze
  NUMBERS = %i[ ms connect_ms wait_ms download_ms shown_ms ready_ms tap_ms status bytes ].freeze
  MOST_ROWS = 100
  LARGEST = 1.day.in_milliseconds
  ID = /\A[\w-]{1,100}\z/

  def self.record(rows, **shared)
    Array(rows).first(MOST_ROWS).each do |row|
      next unless row.is_a?(Hash) && row["name"].in?(NAMES)

      Tracing.note("browser", row["name"], **shared, **new(row).fields)
    end
  end

  def initialize(row)
    @row = row
  end

  def fields
    path = text("path")
    {
      time: (number("ago") || 0).fdiv(1000).seconds.ago,
      id: @row["id"].to_s[ID],
      path:,
      game: path.to_s[ErrorEvent::GAME_PAGE, 1]&.to_i,
      tap: text("tap"),
      **NUMBERS.index_with { |name| number(name.to_s) }
    }
  end

  private

  def number(name)
    value = @row[name]
    value.clamp(0, LARGEST).round(1) if value.is_a?(Numeric)
  end

  def text(name)
    Redactor.clean(@row[name]).truncate(200) if @row[name].is_a?(String)
  end
end
