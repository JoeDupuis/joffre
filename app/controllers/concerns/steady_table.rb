module SteadyTable
  extend ActiveSupport::Concern

  ATTEMPTS = 3

  private

  def render_steady_table(game_id)
    ATTEMPTS.times do |attempt|
      last_attempt = attempt == ATTEMPTS - 1
      Game.connection.clear_query_cache
      before = last_move_number(game_id)
      Current.game = @game = Game.find(game_id)
      return false unless Current.player

      begin
        page = yield
        if last_attempt || last_move_number(game_id) == before
          render html: page
          return true
        end
      rescue ActionView::Template::Error
        raise if last_attempt
        sleep 0.05
      end
    end
  end

  def last_move_number(game_id)
    Move.uncached { Move.where(game_id:).maximum(:number) }
  end
end
