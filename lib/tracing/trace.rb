module Tracing
  class Trace
    MOST_SPANS = 300
    FIELDS = %i[
      time release kind name id parent turbo ms status method path format prefetch user game device screen network error
      sql_ms sql_count view_ms attempt wait_ms connect_ms download_ms redirect_ms ready_ms shown_ms bytes tap tap_ms
      visit level detail message place ray line_ms front_ms body_ms player_line_ms edge_ms origin_ms city_ms server_ms spans spans_dropped
    ].freeze

    def self.clock
      Process.clock_gettime(Process::CLOCK_MONOTONIC, :float_millisecond)
    end

    def initialize(time: Time.now, release: Rails.configuration.x.release, **fields)
      @started = self.class.clock
      @fields = { time: time.utc.iso8601(3), release:, **fields }
      @spans = []
      @queries = 0
      @query_ms = 0
      @dropped = 0
    end

    def [](field)
      @fields[field]
    end

    def []=(field, value)
      @fields[field] = value
    end

    def span(name, detail, started:, ms:)
      if name == "sql"
        @queries += 1
        @query_ms += ms
      end
      return @dropped += 1 if @spans.size >= MOST_SPANS

      @spans << { name:, detail:, at: (started - @started).round(1), ms: ms.round(2) }
    end

    def finish
      @fields[:ms] = (self.class.clock - @started).round(1)
      @fields.merge!(sql_ms: @query_ms.round(1), sql_count: @queries)
      @fields[:spans] = @spans if @spans.any?
      @fields[:spans_dropped] = @dropped if @dropped.positive?
      row
    end

    def row
      @fields.slice(*FIELDS).compact
    end
  end
end
