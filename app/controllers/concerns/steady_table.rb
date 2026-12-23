module SteadyTable
  extend ActiveSupport::Concern

  ATTEMPTS = 3

  private

  def render_steady_table(game_id)
    ATTEMPTS.times do |attempt|
      last_attempt = attempt == ATTEMPTS - 1
      self.response_body = nil
      Game.connection.clear_query_cache
      Current.game = @game = Game.find(game_id)
      before = last_move_number

      begin
        yield
        break if last_attempt || last_move_number == before
      rescue ActionView::Template::Error
        raise if last_attempt
        sleep 0.05
      end
    end
  end

  def last_move_number
    Move.uncached { Move.where(game_id: @game.id).maximum(:number) }
  end
end
