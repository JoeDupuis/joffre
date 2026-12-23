module Games
  class RematchesController < ApplicationController
    include GameScoped

    def create
      redirect_to @game.rematch!(Current.user)
    rescue ArgumentError, ActiveRecord::RecordInvalid
      redirect_to games_path, alert: failure_message
    end
  end
end
