module Tracing
  class LineCheck < RepeatedCheck
    TIMEOUT = 4
    PORT = 443

    def initialize(host, port: PORT)
      @host = host
      @port = port
      @results = []
    end

    def check(time = Time.now)
      minute = time.utc.beginning_of_minute
      finish_minute if @minute && @minute != minute
      @minute = minute

      row = timed { look_up } unless @address
      row = timed { @address.connect(timeout: TIMEOUT).close } if @address
      @results << row[:ms]
      Tracing.note("line", "cloudflare", time:, **row)
    end

    private

    def look_up
      @address = Addrinfo.getaddrinfo(@host, @port, :INET, :STREAM).first
    end

    def finish_minute
      minute, results = @minute, @results
      @results = []
      @address = nil if results.none?
      Tracing.safely { Rails.application.executor.wrap { LineReading.keep(minute, results) } }
    end
  end
end
