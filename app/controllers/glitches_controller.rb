class GlitchesController < ApplicationController
  SIZE_LIMIT = 64.kilobytes

  allow_unauthenticated_access
  skip_forgery_protection
  rate_limit to: 40, within: 5.minutes, only: :create, with: -> { head :too_many_requests }

  def create
    return head :content_too_large if request.content_length.to_i > SIZE_LIMIT

    authenticated?
    ErrorReport.record_from_browser(
      **glitch_params.to_h.symbolize_keys,
      steps: params[:steps],
      user: Current.user,
      game: ErrorEvent.game_on(params[:page], Current.user),
      user_agent: request.user_agent,
      created_at: params[:ago].to_i.clamp(0, 1.week.to_i).seconds.ago
    )
    head :no_content
  end

  private

  def glitch_params
    { name: "" }.merge(params.permit(:name, :message, :stack, :page, :screen, :release, :request_id).to_h.symbolize_keys)
  end
end
