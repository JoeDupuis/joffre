class ApplePush
  APP = "ca.joffre.app"
  DEVICE = %r{\Ahttps://api\.push\.apple\.com/3/device/\h{64,200}\z}
  TOKEN_LASTS = 40.minutes
  GONE = %w[ BadDeviceToken DeviceTokenNotForTopic ExpiredToken Unregistered ].freeze
  LOCK = Mutex.new

  class Expired < StandardError; end
  class Refused < StandardError; end

  class << self
    def enabled?
      settings.signing_key.present? && settings.key_id.present? && settings.team_id.present?
    end

    def device?(endpoint)
      DEVICE.match?(endpoint.to_s)
    end

    def deliver(endpoint, title:, body:, path:, tag:)
      response = post(endpoint, headers(tag), { aps: { alert: { title:, body: }, sound: "default", "thread-id": tag }, path: }.to_json)
      return if response.status == 200

      reason = JSON.parse(response.body.to_s)["reason"] rescue nil
      raise Expired if response.status == 410 || GONE.include?(reason)
      raise Refused, "Apple answered #{response.status} #{reason}".strip
    end

    private

    def settings
      Rails.configuration.x.apple_push
    end

    def post(url, headers, body)
      response = HTTPX.with(timeout: { connect_timeout: 5, request_timeout: 10 }).post(url, headers:, body:)
      raise response.error if response.is_a?(HTTPX::ErrorResponse)

      response
    end

    def headers(tag)
      {
        "authorization" => "bearer #{token}",
        "content-type" => "application/json",
        "apns-topic" => APP,
        "apns-push-type" => "alert",
        "apns-priority" => "10",
        "apns-expiration" => 1.day.from_now.to_i.to_s,
        "apns-collapse-id" => tag
      }
    end

    def token
      LOCK.synchronize do
        if @token.nil? || @key_id != settings.key_id || @made_at < TOKEN_LASTS.ago
          @key_id = settings.key_id
          @made_at = Time.current
          @token = JWT.encode({ iss: settings.team_id, iat: @made_at.to_i }, OpenSSL::PKey.read(settings.signing_key), "ES256", { kid: @key_id })
        end
        @token
      end
    end
  end
end
