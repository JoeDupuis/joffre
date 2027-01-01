class ScreenshotsController < ApplicationController
  include AdminOnly

  def show
    screenshot = ErrorReport.written.find(params[:player_comment_id]).screenshots.first!
    send_data screenshot.image, type: "image/jpeg", disposition: "inline"
  end
end
