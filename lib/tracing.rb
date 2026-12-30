require "tracing/trace"
require "tracing/log"
require "tracing/server_log"
require "tracing/arrival"
require "tracing/requests"
require "tracing/jobs"
require "tracing/outside_calls"
require "tracing/spans"
require "tracing/repeated_check"
require "tracing/line_check"
require "tracing/tunnel_check"
require "tracing/round_trip_check"

module Tracing
  ID = /\A\h{8}(?:-\h{4}){3}-\h{12}\z/
  GAME_PAGE = %r{\A/games/(\d{1,18})(?!\d)}

  class << self
    attr_writer :directory

    def directory
      @directory ||= Rails.root.join("storage/traces")
    end

    def on?
      Rails.configuration.x.traces.on
    end

    def game_in(path)
      path.to_s[GAME_PAGE, 1]&.to_i
    end

    def current
      ActiveSupport::IsolatedExecutionState[:trace]
    end

    def record(kind, name = nil, **fields)
      return yield(nil) unless on?

      outer = current
      trace = ActiveSupport::IsolatedExecutionState[:trace] = Trace.new(kind:, name:, **fields)
      begin
        yield trace
      rescue Exception => error
        trace[:error] ||= error.class.name
        raise
      ensure
        ActiveSupport::IsolatedExecutionState[:trace] = outer
        safely { Log.write(trace.finish) }
      end
    end

    def note(kind, name, **fields)
      safely { Log.write(Trace.new(kind:, name:, **fields).row) } if on?
    end

    def start_checks
      host = Rails.configuration.x.host.presence
      return unless on? && host

      [ LineCheck.new(host), TunnelCheck.new, RoundTripCheck.new(host) ].map do |check|
        Thread.new { check.run }.tap { |thread| thread.name = check.class.name.demodulize.underscore }
      end
    end

    def keep(part)
      safely { Log.append(yield, part:) } if on?
    end

    def safely
      yield
    rescue StandardError => error
      Rails.logger.error("Could not trace: #{error.class} #{error.message}")
      nil
    end
  end
end
