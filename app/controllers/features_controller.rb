class FeaturesController < ApplicationController
  include AdminOnly

  def index
    @features = Feature::NAMES.map { |name| Feature.named(name) }
  end

  def update
    feature = Feature.named(params[:name])
    feature.switch(params[:everyone] == "true") if params.key?(:everyone)
    feature.update!(ends_on: params[:ends_on]) if params.key?(:ends_on)
    redirect_to features_path, notice: success_message
  end
end
