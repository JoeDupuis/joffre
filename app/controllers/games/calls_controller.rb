module Games
  class CallsController < ApplicationController
    include GameScoped

    rate_limit to: 20, within: 1.minute, by: -> { Current.user.id }, only: :show

    def show
      return head :not_found if Current.player.nil? || @game.public?

      render json: { ice_servers: CallRelay.ice_servers, now: Time.current.to_f }
    end
  end
end
