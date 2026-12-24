module Tracing
  module ServerLog
    LONGEST = 20_000
    STARTED = /\A(Started \w+|Finished) "(.*)"(.*) for \S+ at .*\z/
    PARAMETERS = /\A\s*Parameters: \{/
    OURS = %r{\A\s*(?:Processing by [\w:]+#\w+ as (?:\w*|\*/\*)|Render(?:ed|ing) [\w/. \[\]-]+(?:\(Duration: [\w.: |]+\))?)\z}
    STRING = /"((?:[^"\\]|\\.)*)(?:"|\z)(\s*=>)?/
    NAME = /\A\w{1,40}\z/
    NUMBER = /\A\d{1,5}\z/
    RECORD_NAME = /(?:\A|_)id\z/
    RECORD_NUMBER = /\A\d{1,18}\z/
    TAG = /\A[A-Z]\w*(?:::\w+)*\z/

    class << self
      def copy(severity, message, tags)
        return if message.blank? || Thread.current[:copying_log]

        Thread.current[:copying_log] = true
        Tracing.keep("logs") { row(severity, clean(message, tags), tags) }
      ensure
        Thread.current[:copying_log] = false
      end

      def clean(message, tags = [])
        text = message.is_a?(Exception) ? [ "#{message.class} (#{message.message})", *message.backtrace ].join("\n") : message.to_s
        text = Redactor.utf8(text).first(LONGEST).gsub(tags.map { |tag| "[#{tag}] " }.join, "")
        case text
        when STARTED then "#{$1} #{Redactor.clean_path($2.split("?").first)}#{$3}"
        when PARAMETERS then clean_parameters(text)
        when OURS then text.strip
        else Redactor.clean_report(text)
        end
      end

      private

      def row(severity, text, tags)
        {
          time: Time.now.utc.iso8601(3),
          release: Rails.configuration.x.release,
          level: ::Logger::SEV_LABEL.fetch(severity, "ANY").downcase,
          id: tags.reverse.find { |tag| tag.to_s.match?(ID) },
          tags: tags.grep(TAG).presence,
          pid: Process.pid,
          text:
        }.compact
      end

      def clean_parameters(text)
        name = nil
        text.strip.gsub(STRING) do
          value, arrow = $1, $2
          shown = value == "[FILTERED]" || value.match?(arrow ? NAME : name.to_s.match?(RECORD_NAME) ? RECORD_NUMBER : NUMBER)
          name = arrow && value
          %("#{shown ? value : "[hidden]"}"#{arrow})
        end
      end
    end

    def add(severity, message = nil, progname = nil)
      severity ||= ::Logger::UNKNOWN
      return true if severity < level

      message = block_given? ? yield : progname if message.nil?
      ServerLog.copy(severity, message, formatter.respond_to?(:current_tags) ? formatter.current_tags.dup : [])
      super(severity, message, progname, &nil)
    end
  end
end
