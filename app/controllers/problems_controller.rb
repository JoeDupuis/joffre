class ProblemsController < ApplicationController
  SCREEN_CODE_LIMIT = 20

  allow_suspended_access
  before_action :set_game
  rate_limit to: 5, within: 10.minutes, by: -> { Current.user.id }, only: :create, with: -> { redirect_to place, alert: t("rate_limited") }

  def new
  end

  def create
    details = parsed_details
    screenshot = find_screenshot
    ErrorReport.record_message(
      params[:kind] == "idea" ? :idea : :feedback,
      params[:message].to_s.strip.first(ErrorReport::MESSAGE_LIMIT),
      user: Current.user,
      game: @game,
      page: place,
      user_agent: Device.agent_of(request),
      screen: details["screen"].to_s,
      release: details["release"].to_s,
      steps: details["steps"],
      screen_code:,
      screenshot:
    )
    return redirect_to place, alert: t(".no_screenshot") if params[:screenshot].present? && !screenshot

    redirect_to place, notice: success_message
  end

  private

  def find_screenshot
    Screenshot.from(Current.user, params[:screenshot])
  rescue PhotoCell::Unavailable => error
    Rails.error.report(error, handled: true)
    nil
  end

  def set_game
    @game = Current.user.games.find_by(id: params[:game_id])
  end

  def place
    return game_path(@game) if @game

    origin || settings_path
  end

  def origin
    path = params[:from].to_s
    path if path.match?(%r{\A/(?!/)[\w/.%-]*\z}) && path != new_problem_path
  end

  def back_label
    return "problems.new.back_to_game" if @game

    { root_path => "settings.show.back", settings_path => "settings.show.back_here" }.fetch(place, "problems.new.back")
  end

  def screen_code
    code = params[:screen_code].to_s.first(SCREEN_CODE_LIMIT).upcase
    code if @game && ScreenCode.read(code)&.start_with?("#{@game.id}-")
  end
  helper_method :place, :origin, :back_label, :screen_code

  def parsed_details
    details = JSON.parse(params[:details].to_s.first(GlitchesController::SIZE_LIMIT))
    details.is_a?(Hash) ? details : {}
  rescue JSON::ParserError
    {}
  end
end
