class TesterTask
  class Unavailable < StandardError; end

  URL = URI("https://api.anthropic.com/v1/claude_code/routines/trig_01GgkDhT5QarMN4ZKHMoU9b4/fire")
  VERSION = "2026-10-21"
  TROUBLE = [ SystemCallError, SocketError, IOError, Timeout::Error, OpenSSL::SSL::SSLError, Net::ProtocolError ].freeze

  class << self
    def enabled?
      key.present?
    end

    def start(testers)
      response = post({ text: testers.map(&:for_claude).to_json }.to_json)
      raise Unavailable, "Claude answered #{response.code}" unless response.is_a?(Net::HTTPSuccess)
    rescue *TROUBLE => error
      raise Unavailable, "Claude did not answer: #{error.class}"
    end

    private

    def key
      Rails.configuration.x.android_tester_task_key
    end

    def post(body)
      Net::HTTP.start(URL.host, 443, use_ssl: true, open_timeout: 5, read_timeout: 30) do |http|
        http.post(URL.path, body, "Authorization" => "Bearer #{key}", "anthropic-version" => VERSION, "Content-Type" => "application/json")
      end
    end
  end
end
