class TraceBucket
  class Unavailable < StandardError; end

  NAME = "joffre-traces"
  TROUBLE = [ SystemCallError, SocketError, IOError, Timeout::Error, OpenSSL::SSL::SSLError, Net::ProtocolError ].freeze

  class << self
    def enabled?
      settings.account_id.present? && settings.access_key_id.present? && settings.secret_access_key.present?
    end

    def put(key, body)
      uri = URI("https://#{settings.account_id}.r2.cloudflarestorage.com/#{NAME}/#{key}")
      request = Net::HTTP::Put.new(uri, signer.sign_request(http_method: "PUT", url: uri, body:).headers)
      request.body = body
      response = Net::HTTP.start(uri.host, 443, use_ssl: true, open_timeout: 5, read_timeout: 20) { |http| http.request(request) }
      raise Unavailable, "R2 answered #{response.code}" unless response.is_a?(Net::HTTPSuccess)
    rescue *TROUBLE => error
      raise Unavailable, "R2 did not answer: #{error.class}"
    end

    private

    def settings
      Rails.configuration.x.traces
    end

    def signer
      Aws::Sigv4::Signer.new(service: "s3", region: "auto", access_key_id: settings.access_key_id, secret_access_key: settings.secret_access_key, uri_escape_path: false)
    end
  end
end
