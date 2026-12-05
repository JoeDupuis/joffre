class AddVotedToEndToPlayers < ActiveRecord::Migration[8.1]
  def change
    add_column :players, :voted_to_end, :boolean, default: false, null: false
  end
end
