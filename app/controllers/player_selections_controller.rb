class PlayerSelectionsController < ApplicationController
  include AdminOnly

  before_action :require_choice

  def create
    if @chosen.is_a?(Feature) && @chosen.over?
      flash[:alert] = t(".ended")
    else
      added = @chosen.add(@people)
      flash[:notice] = added.positive? ? t(".success", count: added, to: chosen_name) : t(".already", to: chosen_name)
    end
    redirect_back_or_to players_path
  end

  def destroy
    removed = @chosen.remove(@people)
    still_on = @chosen.is_a?(Feature) ? @chosen.chosen_by_group.where(user: @people).distinct.count(:user_id) : 0

    flash[:notice] = removed.positive? ? t(".success", count: removed, to: chosen_name) : t(".none", to: chosen_name)
    flash[:alert] = t(".still_on", count: still_on) if still_on.positive?
    redirect_back_or_to players_path
  end

  private

  def require_choice
    kind, key = params[:to].to_s.split("-", 2)
    @chosen = { "group" => -> { Group.find_by(id: key) }, "switch" => -> { Feature.named(key) } }[kind]&.call
    @people = User.humans.where(id: params[:user_ids])
    redirect_back_or_to players_path, alert: failure_message if @chosen.nil? || @people.none?
  end

  def chosen_name
    @chosen.is_a?(Feature) ? t("features.names.#{@chosen.name}") : @chosen.name
  end
end
