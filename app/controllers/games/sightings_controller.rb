module Games
  class SightingsController < ApplicationController
    include GameScoped

    before_action :require_authentication

    def create
      Current.player&.saw!(move: params[:move].to_i, cleared: params[:cleared].to_i)
      head :no_content
    end
  end
end
