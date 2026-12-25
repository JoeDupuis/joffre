class AddFriendLinkTokenToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :friend_link_token, :string
    add_index :users, :friend_link_token, unique: true
  end
end
