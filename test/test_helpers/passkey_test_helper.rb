require "webauthn/fake_client"

module PasskeyTestHelper
  ORIGIN = "http://www.example.com"

  def passkey_client(origin: ORIGIN)
    WebAuthn::FakeClient.new(origin)
  end

  def create_passkey(client, user_verified: true, challenge: nil)
    post options_passkeys_path, as: :json
    challenge ||= response.parsed_body["challenge"]
    post passkeys_path, params: { credential: client.create(challenge:, user_verified:) }, as: :json
  end

  def sign_in_with_passkey(client, user, user_verified: true, user_handle: user.reload.passkey_handle, attachment: "platform")
    post options_passkey_session_path, as: :json
    credential = client.get(challenge: response.parsed_body["challenge"], rp_id: URI(ORIGIN).host, user_verified:, user_handle: WebAuthn.configuration.encoder.decode(user_handle)).merge("authenticatorAttachment" => attachment)
    post passkey_session_path, params: { credential: }, as: :json
    credential
  end
end
