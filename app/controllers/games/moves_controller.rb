module Games
  class MovesController < ApplicationController
    include GameScoped
    include SteadyTable

    before_action :require_authentication

    def index
      return head :not_found if Current.player.nil? || @game.pending?

      rendered = render_steady_table(@game.id) do
        replay = Replay.new(@game, Current.player)
        @tables = [ *past_tables(replay), replay.current_table ]

        render_to_string :index, layout: false
      end
      head :not_found unless rendered
    end

    private

    def past_tables(replay)
      return replay.tables_after(params[:after].to_i) unless params[:again]

      params[:after] ? replay.all_tables_after(params[:after].to_i) : replay.tables_since_your_move
    end
  end
end
