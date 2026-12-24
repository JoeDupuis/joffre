class Gravatar
  class Unavailable < StandardError; end

  HOST = "gravatar.com"

  class << self
    def enabled?
      Rails.configuration.x.gravatar
    end

    def fetch(email_address)
      response = ask("/avatar/#{Digest::SHA256.hexdigest(email_address)}?s=#{Photo::SIZE}&d=404&r=g")
      return if response.is_a?(Net::HTTPNotFound)
      raise Unavailable, "Gravatar answered #{response.code}" unless response.is_a?(Net::HTTPOK)

      response.body
    rescue SystemCallError, SocketError, IOError, Timeout::Error, OpenSSL::SSL::SSLError, Net::ProtocolError => error
      raise Unavailable, "#{error.class}: #{error.message}"
    end

    private

    def ask(path)
      Net::HTTP.start(HOST, 443, use_ssl: true, open_timeout: 5, read_timeout: 10) { |http| http.get(path) }
    end
  end
end
