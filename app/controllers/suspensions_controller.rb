class SuspensionsController < ApplicationController
  include AdminOnly

  def create
    person = User.humans.find(params[:user_id])
    if Suspension.new(person).start
      redirect_to player_reports_path, notice: t(".success", name: person.name)
    else
      redirect_to player_reports_path, alert: failure_message
    end
  end

  def destroy
    person = User.suspended.find(params[:id])
    Suspension.new(person).lift
    redirect_to player_reports_path, notice: t(".success", name: person.name)
  end
end
