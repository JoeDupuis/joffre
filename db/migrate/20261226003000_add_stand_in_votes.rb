class AddStandInVotes < ActiveRecord::Migration[8.1]
  def change
    add_column :games, :turn_started_at, :datetime
    add_column :games, :asked_for_stand_in, :boolean, default: false, null: false
    add_column :players, :voted_for_stand_in, :boolean, default: false, null: false

    up_only { execute "UPDATE games SET turn_started_at = STRFTIME('%Y-%m-%d %H:%M:%f', 'now') WHERE status IN (1, 2)" }
  end
end
