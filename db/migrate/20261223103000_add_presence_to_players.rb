class AddPresenceToPlayers < ActiveRecord::Migration[8.1]
  def change
    add_column :players, :watching, :boolean, default: false, null: false
    add_column :players, :last_seen_at, :datetime
  end
end
