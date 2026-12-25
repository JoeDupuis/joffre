class GroupsController < ApplicationController
  include AdminOnly

  def index
    @groups = Group.by_name.includes(:memberships, :features)
  end

  def create
    group = Group.new(group_params)
    if group.save
      redirect_to players_path(to: "group-#{group.id}"), notice: success_message
    else
      redirect_to groups_path, alert: failure_message
    end
  end

  def update
    if Group.find(params[:id]).update(group_params)
      redirect_to groups_path, notice: success_message
    else
      redirect_to groups_path, alert: failure_message
    end
  end

  def destroy
    Group.find(params[:id]).destroy!
    redirect_to groups_path, notice: success_message
  end

  private

  def group_params
    params.expect(group: [ :name ])
  end
end
