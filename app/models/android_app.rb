class AndroidApp
  APPS = {
    "io.dupuis.joffre.trial" => [ "41:38:26:F2:3F:12:32:79:63:A3:2E:94:BF:BA:30:AA:85:F2:BC:4B:34:3F:FD:54:F0:45:21:8A:55:0B:C3:41" ]
  }.freeze
  RIGHTS = %w[ delegate_permission/common.handle_all_urls delegate_permission/common.get_login_creds ].freeze

  def self.links
    APPS.map do |package, keys|
      { relation: RIGHTS, target: { namespace: "android_app", package_name: package, sha256_cert_fingerprints: keys } }
    end
  end

  def self.passkey_origins
    APPS.values.flatten.map { |key| "android:apk-key-hash:#{Base64.urlsafe_encode64([ key.delete(":") ].pack("H*"), padding: false)}" }
  end
end
