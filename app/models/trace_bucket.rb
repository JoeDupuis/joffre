class TraceBucket
  class Unavailable < StandardError; end

  NAME = "joffre-traces"
  LINKS_LAST = 15.minutes
  TROUBLE = [ SystemCallError, SocketError, IOError, Timeout::Error, OpenSSL::SSL::SSLError, Net::ProtocolError ].freeze

  class << self
    def enabled?
      settings.account_id.present? && settings.access_key_id.present? && settings.secret_access_key.present?
    end

    def folder(day)
      "raw/#{day}/"
    end

    def put(key, body)
      ask(Net::HTTP::Put, address(key), body)
    end

    def keys(day)
      listing = ask(Net::HTTP::Get, address("", "list-type" => 2, "prefix" => folder(day))).body
      Nokogiri::XML(listing).remove_namespaces!.xpath("//Contents/Key").map(&:text)
    end

    def link(key)
      signer.presign_url(http_method: "GET", url: address(key), expires_in: LINKS_LAST.to_i, body_digest: "UNSIGNED-PAYLOAD").to_s
    end

    private

    def settings
      Rails.configuration.x.traces
    end

    def address(key, query = nil)
      "https://#{settings.account_id}.r2.cloudflarestorage.com/#{NAME}/#{key}#{"?#{query.to_query}" if query}"
    end

    def signer
      Aws::Sigv4::Signer.new(service: "s3", region: "auto", access_key_id: settings.access_key_id, secret_access_key: settings.secret_access_key, uri_escape_path: false)
    end

    def ask(verb, url, body = "")
      uri = URI(url)
      request = verb.new(uri, signer.sign_request(http_method: verb::METHOD, url:, body:).headers)
      request.body = body if request.request_body_permitted?
      response = Net::HTTP.start(uri.host, 443, use_ssl: true, open_timeout: 5, read_timeout: 20) { |http| http.request(request) }
      raise Unavailable, "R2 answered #{response.code}" unless response.is_a?(Net::HTTPSuccess)

      response
    rescue *TROUBLE => error
      raise Unavailable, "R2 did not answer: #{error.class}"
    end
  end
end
