class TesterTasksController < ApplicationController
  include AdminOnly

  def create
    if TesterTask.replace(params[:task_key].to_s).persisted?
      AddAndroidTestersJob.perform_later
      redirect_to android_testers_path, notice: success_message
    else
      redirect_to android_testers_path, alert: failure_message
    end
  end

  def destroy
    TesterTask.delete_all
    redirect_to android_testers_path, notice: success_message
  end
end
