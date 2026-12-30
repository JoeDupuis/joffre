class BrowserSessionsController < ApplicationController
  allow_unauthenticated_access
  allow_suspended_access

  def show
    response.headers["Cache-Control"] = "no-store"
    render json: { id: browser_session, token: form_authenticity_token }
  end
end
