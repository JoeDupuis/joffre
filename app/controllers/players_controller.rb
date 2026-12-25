class PlayersController < ApplicationController
  include AdminOnly

  def index
    @players = User.humans.includes(:groups).order(Arel.sql("name COLLATE NOCASE"), :id)
    @features = Feature.every
    @groups = Group.by_name
    @chosen = FeatureMembership.pluck(:feature_id, :user_id).to_set
    @games = Player.group(:user_id).count
    response.headers["Cache-Control"] = "no-store"
  end
end
