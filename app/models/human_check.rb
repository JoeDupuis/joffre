class HumanCheck
  class Unavailable < StandardError; end

  FIELD = "cf-turnstile-response"
  ENDPOINT = URI("https://challenges.cloudflare.com/turnstile/v0/siteverify")
  TOKEN_LIMIT = 2048
  OUTAGE_CODES = %w[missing-input-secret invalid-input-secret internal-error]

  class << self
    def enabled?
      site_key.present? && secret_key.present?
    end

    def site_key
      Rails.configuration.x.turnstile.site_key
    end

    def passed?(token)
      return true unless enabled?
      return false unless token.is_a?(String) && token.present? && token.length <= TOKEN_LIMIT

      accepted?(verdict(token))
    rescue Unavailable => error
      Rails.error.report(error, handled: true)
      true
    end

    private

    def secret_key
      Rails.configuration.x.turnstile.secret_key
    end

    def accepted?(verdict)
      return true if verdict["success"]

      codes = Array(verdict["error-codes"])
      raise Unavailable, "Turnstile answered #{codes.inspect}" if codes.intersect?(OUTAGE_CODES)

      false
    end

    def verdict(token)
      response = ask(token)
      raise Unavailable, "Turnstile answered #{response.code}" if response.is_a?(Net::HTTPServerError)

      JSON.parse(response.body)
    rescue SystemCallError, SocketError, IOError, Timeout::Error, OpenSSL::SSL::SSLError, Net::ProtocolError, JSON::ParserError => error
      raise Unavailable, "#{error.class}: #{error.message}"
    end

    def ask(token)
      Net::HTTP.start(ENDPOINT.host, ENDPOINT.port, use_ssl: true, open_timeout: 3, read_timeout: 5) do |http|
        http.post(ENDPOINT.path, URI.encode_www_form(secret: secret_key, response: token))
      end
    end
  end
end
