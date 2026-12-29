module Tracing
  module Arrival
    EDGE = /\A(\d{10}) (\d{1,3}) (\d{1,6}) (\d{1,6})\z/
    PROXY = /\At=(\d{13})\z/
    RAY = /\A(\h{16})(?:-[A-Z]{3})?\z/
    BELIEVABLE = 10.minutes.in_milliseconds

    class << self
      def of(env, now: Process.clock_gettime(Process::CLOCK_REALTIME, :float_millisecond))
        edge = EDGE.match(env["HTTP_X_EDGE_STAMP"].to_s)
        proxy = env["HTTP_X_REQUEST_START"].to_s[PROXY, 1]&.to_i
        {
          ray: env["HTTP_CF_RAY"].to_s[RAY, 1],
          line_ms: (between(edge[1].to_i * 1000 + edge[2].to_i, proxy) if edge && proxy),
          front_ms: (between(proxy, now) if proxy),
          body_ms: env["puma.request_body_wait"]&.round(1),
          player_line_ms: (edge.values_at(3, 4).map(&:to_i).max.nonzero? if edge)
        }
      end

      private

      def between(start, finish)
        (finish - start).round(1).then { |ms| ms if ms.abs < BELIEVABLE }
      end
    end
  end
end
