class SignInRequestsController < ApplicationController
  allow_unauthenticated_access
  rate_limit to: 10, within: 3.minutes, only: :create, with: -> { redirect_to new_session_path, alert: t("rate_limited") }
  rate_limit to: 5, within: 15.minutes, only: :create, name: "address", by: -> { params[:email_address].to_s.strip.downcase }, with: -> { redirect_to new_session_path, alert: t("rate_limited") }

  def show
    @email_address = session[:sign_in_email_address]
    redirect_to new_session_path unless @email_address
  end

  def create
    return refuse(t("sign_in_requests.create.human_check")) unless HumanCheck.passed?(params[HumanCheck::FIELD])

    link = SignInLink.send_to(params[:email_address], return_to: requested_page)
    return refuse(failure_message) unless link.persisted?

    session[:sign_in_email_address] = link.email_address
    redirect_to sign_in_request_path
  end

  private

  def refuse(message)
    flash.now[:alert] = message
    render "sessions/new", status: :unprocessable_entity
  end

  def requested_page
    return unless page = session[:return_to_after_authenticating]

    URI(page).request_uri
  end
end
