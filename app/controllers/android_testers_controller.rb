class AndroidTestersController < ApplicationController
  include AdminOnly

  def index
    @testers = AndroidTester.waiting_first
    @task = TesterTask.current
    response.headers["Cache-Control"] = "no-store"
  end

  def update
    if AndroidTester.find(params[:id]).add!(params[:email_address])
      redirect_to android_testers_path, notice: success_message
    else
      redirect_to android_testers_path, alert: failure_message
    end
  end
end
