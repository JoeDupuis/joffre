class DashboardController < ApplicationController
  include ConsistentReads

  allow_unauthenticated_access if: -> { request.local? && !authenticated? && User.local_player.present? }
  read_consistently only: :index

  def index
    return render :welcome unless authenticated?

    @invitations = Current.user.invitations_to_answer
    @your_turn_games = (@games = Current.user.listed_games.unfinished.to_a).select do |game|
      game.turn_player&.user_id == Current.user.id
    end
  end
end
