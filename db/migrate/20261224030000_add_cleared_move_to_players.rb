class AddClearedMoveToPlayers < ActiveRecord::Migration[8.1]
  def change
    add_column :players, :cleared_move, :integer, default: 0, null: false
  end
end
