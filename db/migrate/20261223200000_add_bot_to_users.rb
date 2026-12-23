class AddBotToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :bot, :boolean, null: false, default: false
  end
end
