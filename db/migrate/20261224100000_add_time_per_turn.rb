class AddTimePerTurn < ActiveRecord::Migration[8.1]
  def change
    add_column :games, :turn_limit, :integer, default: 0, null: false
    add_column :games, :turn_ends_at, :datetime
    add_column :players, :missed_turns, :integer, default: 0, null: false
    add_column :moves, :by_bot, :boolean, default: false, null: false
  end
end
