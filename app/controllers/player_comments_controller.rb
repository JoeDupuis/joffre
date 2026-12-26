class PlayerCommentsController < ApplicationController
  include AdminOnly

  def index
    @comments = ErrorReport::WRITTEN.index_with { |kind| ErrorReport.where(kind:) }
  end
end
