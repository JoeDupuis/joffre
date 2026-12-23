class AddHiddenToPlayers < ActiveRecord::Migration[8.1]
  def change
    add_column :players, :hidden, :boolean, default: false, null: false
  end
end
