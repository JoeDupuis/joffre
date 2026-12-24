class CallRelay
  class Unavailable < StandardError; end

  DIRECT_ONLY = [ { urls: [ "stun:stun.cloudflare.com:3478" ] } ].freeze
  HOST = "rtc.live.cloudflare.com"
  LASTS = 12.hours
  BLOCKED_BY_BROWSERS = /:53(\?|\z)/

  class << self
    def ice_servers
      return DIRECT_ONLY unless enabled?

      servers = JSON.parse(answer.body).fetch("iceServers")
      Array.wrap(servers).filter_map do |server|
        urls = Array.wrap(server["urls"]).grep_v(BLOCKED_BY_BROWSERS)
        server.slice("username", "credential").merge("urls" => urls) if urls.any?
      end
    rescue Unavailable, SystemCallError, SocketError, IOError, Timeout::Error, OpenSSL::SSL::SSLError, Net::ProtocolError, JSON::ParserError, KeyError => error
      Rails.error.report(error, handled: true)
      DIRECT_ONLY
    end

    def enabled?
      settings.key_id.present? && settings.api_token.present?
    end

    private

    def settings
      Rails.configuration.x.turn
    end

    def answer
      ask.tap { |response| raise Unavailable, "Cloudflare answered #{response.code}" unless response.code.start_with?("2") }
    end

    def ask
      Net::HTTP.start(HOST, 443, use_ssl: true, open_timeout: 3, read_timeout: 5) do |http|
        http.post(
          "/v1/turn/keys/#{settings.key_id}/credentials/generate-ice-servers",
          { ttl: LASTS.to_i }.to_json,
          "Authorization" => "Bearer #{settings.api_token}", "Content-Type" => "application/json"
        )
      end
    end
  end
end
