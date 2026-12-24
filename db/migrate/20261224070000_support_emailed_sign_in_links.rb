class SupportEmailedSignInLinks < ActiveRecord::Migration[8.1]
  def change
    remove_index :sign_in_links, :user_id, unique: true
    change_column_null :sign_in_links, :user_id, true
    add_index :sign_in_links, :user_id
    add_column :sign_in_links, :email_address, :string
    add_column :sign_in_links, :return_to, :string
    add_column :sign_in_links, :code_digest, :string
    add_column :sign_in_links, :code_attempts, :integer, default: 0, null: false
    add_index :sign_in_links, :email_address
    change_column_null :users, :password_digest, true
  end
end
