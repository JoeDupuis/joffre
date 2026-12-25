class SignInRequestsController < ApplicationController
  include PasskeyCeremony
  include SignInPlace

  allow_unauthenticated_access
  rate_limit to: 10, within: 3.minutes, only: :create, with: -> { redirect_to new_session_path, alert: t("rate_limited") }
  before_action :require_human, only: :create
  rate_limit to: 5, within: 15.minutes, only: :create, name: "address", by: -> { params[:email_address].to_s.strip.downcase }, with: -> { redirect_to new_session_path, alert: t("rate_limited") }
  before_action :set_link, only: %i[ show update ]

  def show
  end

  def create
    link = SignInLink.send_to(params[:email_address], return_to: place_to_return_to, email: wanted_email)
    return refuse(failure_message) unless link.persisted?

    session[:sign_in_link_id] = link.id
    session[:sign_in_email] = wanted_email
    redirect_to sign_in_request_path(back: place_to_return_to)
  end

  def update
    if token = @link.exchange_code(params[:code])
      redirect_to sign_in_path(token:)
    else
      redirect_to sign_in_request_path(back: place_to_return_to), alert: failure_message
    end
  end

  private

  def require_human
    refuse(t("sign_in_requests.create.human_check")) unless HumanCheck.passed?(params[HumanCheck::FIELD])
  end

  def set_link
    @link = SignInLink.waiting_for_code.find_by(id: session[:sign_in_link_id]) if session[:sign_in_link_id]
    refuse_code unless @link
  end

  def refuse_code
    worth_saying = session.delete(:sign_in_link_id) || action_name == "update"
    place = usable_place(params[:back])
    redirect_to authenticated? ? place || root_path : new_session_path(back: place), alert: (t("sign_in_requests.expired") if worth_saying)
  end

  def wanted_email
    return "link" if params[:opens_in_app] == "1"

    params[:email_kind].to_s.presence_in(SignInLink::EMAILS) || "code"
  end

  def refuse(message)
    flash.now[:alert] = message
    render "sessions/new", status: :unprocessable_entity
  end
end
