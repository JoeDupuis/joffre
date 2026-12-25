class PasskeySessionsController < ApplicationController
  include PasskeyCeremony

  allow_unauthenticated_access
  rate_limit to: 20, within: 3.minutes, only: :create, with: -> { render json: { error: t("rate_limited") }, status: :too_many_requests }
  rate_limit to: 60, within: 3.minutes, only: :options, name: "options", with: -> { render json: {}, status: :too_many_requests }

  def options
    begin_ceremony Passkey.request_options(relying_party:)
  end

  def create
    passkey = finish_ceremony { |credential, challenge| Passkey.authenticate(credential, challenge:, relying_party:) }

    if passkey
      start_new_session_for passkey.user
      remember_passkey_device(passkey)
      render json: { location: after_authentication_url }, status: :created
    else
      forget_passkey_device
      render json: { error: failure_message }, status: :unprocessable_entity
    end
  end

  def destroy
    forget_passkey_device
    head :no_content
  end
end
