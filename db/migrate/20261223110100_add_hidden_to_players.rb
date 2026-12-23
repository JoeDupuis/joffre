class AddHiddenToPlayers < ActiveRecord::Migration[8.1]
  def up
    add_column :players, :hidden, :boolean, default: false, null: false
    execute "UPDATE players SET last_seen_at = CURRENT_TIMESTAMP WHERE last_seen_at IS NULL"
  end

  def down
    remove_column :players, :hidden
  end
end
