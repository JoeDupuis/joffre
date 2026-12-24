module People
  class ReportsController < ApplicationController
    include PersonScoped

    rate_limit to: 10, within: 1.hour, by: -> { Current.user.id }, only: :create, with: -> { redirect_to person_path(params[:person_id], game_id: params[:game_id]), alert: t("rate_limited") }

    def new
      @report = PlayerReport.new(reason: :messages)
    end

    def create
      @report = PlayerReport.new(report_params.merge(reporter: Current.user, reported: @person, game: @game || last_game_together))
      return render :new, status: :unprocessable_entity unless @report.save

      Current.user.silence!(@person, blocked: true) if params[:block] == "1"
      redirect_to back_to_person, notice: t(".success", name: @person.name)
    end

    private

    def last_game_together
      Current.user.games.where(id: @person.messages.select(:game_id)).order(updated_at: :desc).first
    end

    def report_params
      permitted = params.expect(player_report: [ :reason, :details ])
      permitted[:reason] = nil unless PlayerReport.reasons.key?(permitted[:reason])
      permitted
    end
  end
end
