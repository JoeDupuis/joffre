module Games
  class HidingsController < ApplicationController
    include GameScoped

    def create
      if Current.player && @game.over?
        Current.player.update!(hidden: true)
        redirect_to games_path(params.permit(:finished)), notice: success_message
      else
        redirect_to games_path, alert: failure_message
      end
    end
  end
end
