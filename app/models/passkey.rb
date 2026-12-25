class Passkey < ApplicationRecord
  DEVICES = { "iPhone" => /iPhone/, "iPad" => /iPad/, "Android" => /Android/, "Mac" => /Macintosh/, "Windows" => /Windows/, "Chromebook" => /CrOS/, "Linux" => /Linux/ }

  belongs_to :user

  validates :external_id, presence: true, uniqueness: true
  validates :public_key, :host, presence: true

  scope :at, ->(host) { where(host:) }

  class << self
    def device_name(user_agent)
      DEVICES.find { |_, pattern| pattern.match?(user_agent.to_s) }&.first
    end

    def creation_options(user, relying_party:)
      relying_party.options_for_registration(
        user: { id: user.passkey_handle!, name: user.email_address, display_name: user.name },
        exclude: user.passkeys.pluck(:external_id),
        authenticator_selection: { authenticator_attachment: "platform", resident_key: "required", require_resident_key: true, user_verification: "required" },
        hints: [ "client-device" ]
      )
    end

    def request_options(relying_party:)
      relying_party.options_for_authentication(user_verification: "required")
    end

    def register(user, credential, challenge:, relying_party:, user_agent: nil)
      verified = relying_party.verify_registration(credential, challenge, user_verification: true)
      user.passkeys.create(external_id: verified.id, public_key: verified.public_key, sign_count: verified.sign_count, host: relying_party.id, user_agent:)
    end

    def authenticate(credential, challenge:, relying_party:)
      passkey = nil
      verified, = relying_party.verify_authentication(credential, challenge, user_verification: true) do |presented|
        passkey = find_by(external_id: presented.id)
        raise WebAuthn::Error, "Unknown passkey" unless passkey && presented.user_handle == passkey.user.passkey_handle
        passkey
      end
      passkey.update!(sign_count: verified.sign_count, last_used_at: Time.current)
      passkey
    end
  end

  def device
    self.class.device_name(user_agent)
  end
end
