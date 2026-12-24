class ProblemsController < ApplicationController
  allow_suspended_access
  before_action :set_game
  rate_limit to: 5, within: 10.minutes, by: -> { Current.user.id }, only: :create, with: -> { redirect_to place, alert: t("rate_limited") }

  def new
  end

  def create
    details = parsed_details
    ErrorReport.record_message(
      params[:kind] == "idea" ? :idea : :feedback,
      params[:message].to_s.strip.first(ErrorReport::MESSAGE_LIMIT),
      user: Current.user,
      game: @game,
      page: place,
      user_agent: request.user_agent,
      screen: details["screen"].to_s,
      release: details["release"].to_s,
      steps: details["steps"]
    )
    redirect_to place, notice: success_message
  end

  private

  def set_game
    @game = Current.user.games.find_by(id: params[:game_id])
  end

  def place
    return game_path(@game) if @game

    from_home? ? root_path : settings_path
  end

  def from_home?
    params[:from] == "home"
  end
  helper_method :place, :from_home?

  def parsed_details
    details = JSON.parse(params[:details].to_s.first(GlitchesController::SIZE_LIMIT))
    details.is_a?(Hash) ? details : {}
  rescue JSON::ParserError
    {}
  end
end
