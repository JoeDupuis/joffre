class PlayerCommentsController < ApplicationController
  include AdminOnly

  def index
    @comments = ErrorReport.written
  end
end
