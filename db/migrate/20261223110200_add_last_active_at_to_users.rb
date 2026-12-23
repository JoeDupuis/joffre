class AddLastActiveAtToUsers < ActiveRecord::Migration[8.1]
  def up
    add_column :users, :last_active_at, :datetime
    execute "UPDATE users SET last_active_at = CURRENT_TIMESTAMP"
  end

  def down
    remove_column :users, :last_active_at
  end
end
