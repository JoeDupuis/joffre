class IphoneLinksController < ActionController::Base
  def show
    return head :not_found unless IphoneApp.known?

    expires_in 1.hour, public: true
    render json: IphoneApp.links
  end
end
