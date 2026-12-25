class Features::GroupsController < ApplicationController
  include AdminOnly

  def create
    return redirect_to features_path, alert: t(".ended") if feature.over?

    feature.feature_groups.create_or_find_by!(group: Group.find(params[:group_id]))
    redirect_to features_path, notice: success_message
  end

  def destroy
    feature.feature_groups.where(group_id: params[:id]).destroy_all
    redirect_to features_path, notice: success_message
  end

  private

  def feature
    @feature ||= Feature.named(params[:feature_name])
  end
end
