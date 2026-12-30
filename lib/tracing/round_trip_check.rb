module Tracing
  class RoundTripCheck < RepeatedCheck
    PATH = "/up"
    TIMEOUT = 15
    CITY = /-([A-Z]{3})\z/

    def initialize(host, port: 443, use_ssl: true)
      @http = Net::HTTP.new(host, port)
      @http.use_ssl = use_ssl
      @http.open_timeout = @http.read_timeout = TIMEOUT
      @http.keep_alive_timeout = 60
      @http.max_retries = 0
    end

    def check
      time = Time.now
      row = timed { ask }
      @http.finish if row[:error] && @http.started?
      Tracing.note("line", "round trip", time:, **row)
    end

    private

    def ask
      @http.start unless @http.started?
      response = @http.get(PATH)
      raise Net::ProtocolError, "Answered #{response.code}" unless response.is_a?(Net::HTTPSuccess)

      response["cf-ray"].to_s[CITY, 1]
    end
  end
end
