class DashboardController < ApplicationController
  include ConsistentReads

  before_action :make_friend_link, only: :index
  read_consistently only: :index

  def index
    @invitations = Current.user.invitations_to_answer
    @your_turn_games = (@games = Current.user.listed_games.unfinished.to_a).select do |game|
      game.turn_player&.user_id == Current.user.id
    end
  end

  private

  def make_friend_link
    Current.user.friend_link_token!
  end
end
