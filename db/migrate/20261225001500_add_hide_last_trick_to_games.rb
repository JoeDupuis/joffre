class AddHideLastTrickToGames < ActiveRecord::Migration[8.1]
  def change
    add_column :games, :hide_last_trick, :boolean, default: false, null: false
  end
end
