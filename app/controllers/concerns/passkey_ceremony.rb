module PasskeyCeremony
  extend ActiveSupport::Concern

  CHALLENGE_COOKIE = :passkey_challenge
  DEVICE_PASSKEYS = 5
  RESPONSE_FIELDS = %i[ clientDataJSON attestationObject authenticatorData signature userHandle ].freeze
  INVALID_CREDENTIAL = [ WebAuthn::Error, OpenSSL::OpenSSLError, JSON::ParserError, ArgumentError, TypeError, EOFError ].freeze

  included do
    helper_method :passkeys_on_this_device
  end

  private

  def relying_party
    WebAuthn::RelyingParty.new(name: "Joffre", id: request.host, allowed_origins: [ request.base_url, *AndroidApp.passkey_origins ])
  end

  def begin_ceremony(options)
    cookies.encrypted[CHALLENGE_COOKIE] = { value: options.challenge, httponly: true, same_site: :lax }
    render json: options
  end

  def finish_ceremony
    challenge = cookies.encrypted[CHALLENGE_COOKIE]
    cookies.delete(CHALLENGE_COOKIE)
    raise WebAuthn::Error, "No passkey challenge" if challenge.blank?

    yield credential_params.to_h, challenge
  rescue ActionController::ParameterMissing, *INVALID_CREDENTIAL
    nil
  end

  def credential_params
    params.expect(credential: [ :id, :rawId, :type, :authenticatorAttachment, response: RESPONSE_FIELDS ]).tap do |credential|
      credential.require([ :id, :rawId, :type ])
      credential.require(:response).require(:clientDataJSON)
    end
  end

  def passkeys_on_this_device
    @passkeys_on_this_device ||= Passkey.at(request.host).where(external_id: remembered_passkeys).pluck(:external_id)
  end

  def remembered_passkeys
    cookies[:passkey_device].to_s.split
  end

  def remember_passkey_device(passkey)
    return if params.dig(:credential, :authenticatorAttachment) == "cross-platform"

    remembered = [ passkey.external_id, *remembered_passkeys ].uniq.first(DEVICE_PASSKEYS)
    cookies.permanent[:passkey_device] = { value: remembered.join(" "), httponly: true, same_site: :lax }
  end

  def forget_passkey_device
    cookies.delete(:passkey_device)
  end
end
