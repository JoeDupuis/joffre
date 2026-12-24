class AndroidLinksController < ActionController::Base
  def show
    expires_in 1.hour, public: true
    render json: AndroidApp.links
  end
end
