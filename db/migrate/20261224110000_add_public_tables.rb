class AddPublicTables < ActiveRecord::Migration[8.1]
  def change
    add_column :games, :public, :boolean, default: false, null: false
    add_column :games, :starts_at, :datetime
    add_index :games, [ :public, :status ]
    add_column :players, :bots_answer, :integer
    add_column :players, :waiting_at, :datetime
  end
end
