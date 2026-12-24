module PasskeyCeremony
  extend ActiveSupport::Concern

  RESPONSE_FIELDS = %i[ clientDataJSON attestationObject authenticatorData signature userHandle ].freeze
  INVALID_CREDENTIAL = [ WebAuthn::Error, OpenSSL::OpenSSLError, JSON::ParserError, ArgumentError, TypeError, EOFError ].freeze

  private

  def relying_party
    WebAuthn::RelyingParty.new(name: "Joffre", id: request.host, allowed_origins: [ request.base_url, *AndroidApp.passkey_origins ])
  end

  def begin_ceremony(options)
    session[:passkey_challenge] = options.challenge
    render json: options
  end

  def finish_ceremony
    challenge = session.delete(:passkey_challenge)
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

  def remember_passkey_device
    cookies.permanent[:passkey_device] = { value: "1", httponly: true, same_site: :lax }
  end

  def forget_passkey_device
    cookies.delete(:passkey_device)
  end
end
