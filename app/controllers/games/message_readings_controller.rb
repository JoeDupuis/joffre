module Games
  class MessageReadingsController < ApplicationController
    include GameScoped

    def create
      Current.player&.read_messages!(params[:message].to_i)
      head :no_content
    end
  end
end
