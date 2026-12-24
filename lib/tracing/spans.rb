module Tracing
  module Spans
    SQL_TEXT = /'(?:[^']|'')*(?:'|\z)/
    SQL_NUMBER = /\b\d+(?:\.\d+)?\b/
    SHORTEST_PARTIAL = 1
    VIEWS = "app/views/"

    class << self
      def subscribe
        on("sql.active_record") { |payload| [ "sql", sql(payload) ] unless payload[:cached] || payload[:name] == "SCHEMA" }
        on("render_template.action_view") { |payload| [ "view", view(payload) ] }
        on("render_layout.action_view") { |payload| [ "layout", view(payload) ] }
        on("render_partial.action_view", "render_collection.action_view") { |payload, ms| [ "partial", view(payload) ] if ms >= SHORTEST_PARTIAL }
        on("enqueue.active_job", "enqueue_at.active_job") { |payload| [ "enqueue", payload[:job].class.name ] }
        on("deliver.action_mailer") { |payload| [ "mail", payload[:mailer] ] }
        on("broadcast.action_cable") { [ "broadcast", nil ] }
        on("process_action.action_controller") do |payload|
          Tracing.current[:error] = payload[:exception]&.first
          Tracing.current[:view_ms] = payload[:view_runtime]&.round(1)
          nil
        end
      end

      def sql(payload)
        payload[:sql].to_s.dup.force_encoding(Encoding::UTF_8).scrub.gsub(SQL_TEXT, "?").gsub(SQL_NUMBER, "?").squish.truncate(300)
      end

      private

      def on(*events, &describe)
        events.each do |name|
          ActiveSupport::Notifications.subscribe(name) do |event|
            next unless trace = Tracing.current

            Tracing.safely do
              span, detail = describe.call(event.payload, event.duration)
              trace.span(span, detail, started: event.time * 1000, ms: event.duration) if span
            end
          end
        end
      end

      def view(payload)
        payload[:identifier].to_s.split(VIEWS).last
      end
    end
  end
end
