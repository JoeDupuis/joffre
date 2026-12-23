module Games
  class MovesController < ApplicationController
    include GameScoped
    include SteadyTable

    before_action :require_authentication

    def index
      return head :not_found if Current.player.nil? || @game.pending?

      rendered = render_steady_table(@game.id) do
        replay = Replay.new(@game, Current.player)
        past = params[:again] ? replay.tables_since_your_move : replay.tables_after(params[:after].to_i)
        @tables = [ *past, replay.current_table ]

        render_to_string :index, layout: false
      end
      head :not_found unless rendered
    end
  end
end
