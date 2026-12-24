class AndroidApp
  LINKS = Rails.public_path.join(".well-known/assetlinks.json")

  def self.passkey_origins
    @passkey_origins ||= JSON.parse(LINKS.read).flat_map { |link| link.dig("target", "sha256_cert_fingerprints") }.map do |fingerprint|
      "android:apk-key-hash:#{Base64.urlsafe_encode64([ fingerprint.delete(":") ].pack("H*"), padding: false)}"
    end
  end
end
