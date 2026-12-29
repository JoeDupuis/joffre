class IndexPlayedHandsAndMovesByTime < ActiveRecord::Migration[8.1]
  def change
    add_index :played_hands, :updated_at
    add_index :played_moves, :created_at
  end
end
