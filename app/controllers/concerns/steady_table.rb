module SteadyTable
  extend ActiveSupport::Concern

  private

  def render_steady_table(game_id)
    Game.connection.clear_query_cache
    Game.transaction(requires_new: true, joinable: false) do
      Current.game = @game = Game.find(game_id)
      next false unless Current.player

      render html: yield
      true
    end
  end
end
