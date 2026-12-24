require "net/http"

module Tracing
  module OutsideCalls
    def request(...)
      return super unless started? && Tracing.current

      timed("http") { super }
    end

    private

    def connect
      return super unless Tracing.current

      timed("http connect") { super }
    end

    def timed(name)
      started = Trace.clock
      yield
    ensure
      Tracing.current.span(name, address, started:, ms: Trace.clock - started)
    end
  end
end
