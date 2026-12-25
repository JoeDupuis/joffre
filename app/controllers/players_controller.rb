class PlayersController < ApplicationController
  include AdminOnly

  def index
    @players = User.humans.order(Arel.sql("name COLLATE NOCASE"), :id)
    @features = Feature::NAMES.map { |name| Feature.named(name) }
    @chosen = FeatureMembership.pluck(:feature_id, :user_id).to_set
    response.headers["Cache-Control"] = "no-store"
  end
end
