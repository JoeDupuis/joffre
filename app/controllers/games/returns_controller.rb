module Games
  class ReturnsController < ApplicationController
    include GameScoped

    def create
      @game.welcome_back!(Current.user)
      redirect_to @game
    rescue ArgumentError
      redirect_to games_path, alert: failure_message
    end
  end
end
