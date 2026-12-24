class SignInLinksController < ApplicationController
  rate_limit to: 10, within: 3.minutes, only: :create, with: -> { redirect_to new_sign_in_link_path, alert: t("rate_limited") }

  def new
  end

  def create
    if identity_confirmed?(params[:current_password])
      flash[:sign_in_token] = SignInLink.issue(Current.user)
      redirect_to sign_in_link_path
    else
      redirect_to new_sign_in_link_path, alert: Current.user.password_digest? ? failure_message : t("sign_in_links.create.sign_in_again")
    end
  end

  def show
    return redirect_to new_sign_in_link_path unless flash[:sign_in_token]

    @link = sign_in_url(token: flash[:sign_in_token])
    response.headers["Cache-Control"] = "no-store"
  end
end
