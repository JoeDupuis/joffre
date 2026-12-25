class AddLastHereAtToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :last_here_at, :datetime
  end
end
