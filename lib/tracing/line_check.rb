require "socket"

module Tracing
  class LineCheck
    EVERY = 5
    TIMEOUT = 4
    PORT = 443

    def self.start
      host = Rails.configuration.x.host.presence
      return unless Tracing.on? && host

      Thread.new { new(host).run }.tap { |thread| thread.name = "line check" }
    end

    def initialize(host, port: PORT)
      @host = host
      @port = port
      @results = []
    end

    def run
      sleep EVERY
      loop do
        sleep EVERY - Time.now.to_f % EVERY
        Tracing.safely { check }
      end
    end

    def check(time = Time.now)
      minute = time.utc.beginning_of_minute
      finish_minute if @minute && @minute != minute
      @minute = minute

      ms, error = measure
      @results << ms
      Tracing.note("line", "cloudflare", time:, ms:, error:)
    end

    private

    def measure
      @address ||= Addrinfo.getaddrinfo(@host, @port, :INET, :STREAM).first
      started = Trace.clock
      @address.connect(timeout: TIMEOUT).close
      [ (Trace.clock - started).round(1), nil ]
    rescue SystemCallError, SocketError, IOError => error
      [ nil, error.class.name ]
    end

    def finish_minute
      minute, results = @minute, @results
      @results = []
      @address = nil if results.none?
      Tracing.safely { Rails.application.executor.wrap { LineReading.keep(minute, results) } }
    end
  end
end
