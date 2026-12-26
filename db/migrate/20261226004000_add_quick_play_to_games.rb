class AddQuickPlayToGames < ActiveRecord::Migration[8.1]
  def change
    add_column :games, :quick_play, :boolean, null: false, default: false
  end
end
