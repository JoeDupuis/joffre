class MakePublicTablesOneKind < ActiveRecord::Migration[8.1]
  PENDING = 0
  SLOW = 2
  RELAXED = 3

  class Game < ActiveRecord::Base; end
  class Player < ActiveRecord::Base; end

  def up
    waiting = Game.where(public: true, status: PENDING)
    Player.where(game_id: waiting.where(turn_limit: SLOW).select(:id)).update_all(waiting_at: 1.day.from_now)
    waiting.update_all(turn_limit: RELAXED)
  end

  def down
  end
end
