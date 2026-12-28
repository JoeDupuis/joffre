class PasskeysController < ApplicationController
  include PasskeyCeremony

  rate_limit to: 20, within: 3.minutes, only: %i[ create options ], with: -> { render json: { error: t("rate_limited") }, status: :too_many_requests }

  def new
    session.delete(:after_passkey_offer) unless params[:offer]
    @destination = session[:after_passkey_offer] || root_path
  end

  def options
    begin_ceremony Passkey.creation_options(Current.user, relying_party:)
  end

  def create
    passkey = finish_ceremony do |credential, challenge|
      Passkey.register(Current.user, credential, challenge:, relying_party:, user_agent: Device.agent_of(request))
    end

    if passkey&.persisted?
      remember_passkey_device(passkey)
      flash[:notice] = success_message
      render json: { location: session.delete(:after_passkey_offer) || root_path }, status: :created
    else
      render json: { error: failure_message }, status: :unprocessable_entity
    end
  end

  def destroy
    Current.user.passkeys.find(params[:id]).destroy!
    forget_passkey_device if Current.user.passkeys.at(request.host).none?
    redirect_to edit_account_path, notice: success_message
  end

  private

  def request_authentication
    return super unless request.format.json?

    render json: { location: new_session_path }, status: :unauthorized
  end
end
