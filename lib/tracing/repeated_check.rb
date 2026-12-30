require "net/http"
require "socket"

module Tracing
  class RepeatedCheck
    EVERY = 5

    def run
      sleep EVERY
      loop do
        sleep EVERY - Time.now.to_f % EVERY
        Tracing.safely { check }
      end
    end

    private

    def timed
      started = Trace.clock
      detail = yield
      { ms: (Trace.clock - started).round(1), detail: }
    rescue SystemCallError, SocketError, IOError, Timeout::Error, OpenSSL::SSL::SSLError, Net::ProtocolError => error
      { error: error.class.name }
    end
  end
end
