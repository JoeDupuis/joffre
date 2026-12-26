class DashboardController < ApplicationController
  include ConsistentReads

  allow_unauthenticated_access if: -> { request.local? && !authenticated? && User.local_player.present? }
  read_consistently only: :index

  def index
    return render :welcome unless authenticated?

    @invitations = Current.user.invitations_to_answer
    @your_turn_games, others = Current.user.unfinished_games_by_turn
    @games = @your_turn_games + others
    @resume = @games.find(&:in_progress?) || @games.first
  end
end
