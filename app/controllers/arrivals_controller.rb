class ArrivalsController < ApplicationController
  allow_unauthenticated_access
  rate_limit to: 60, within: 3.minutes, with: -> { redirect_to root_path, alert: t("rate_limited") }

  def show
    arrival = Arrival.find(params[:token])
    return redirect_to root_path unless arrival
    return redirect_to arrival.path if authenticated?
    return redirect_to root_path unless arrival.use_up

    sign_in_with arrival.session
    flash[:notice] = success_message
    redirect_to offer_passkey?(arrival) ? new_passkey_path(offer: 1) : arrival.path
  end

  private

  def sign_in_with(session)
    Current.session = session
    remember_session(session)
  end

  def offer_passkey?(arrival)
    return false unless arrival.passkey? && Current.user.passkeys.at(request.host).none?

    session[:after_passkey_offer] = arrival.path
  end
end
