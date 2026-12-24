class CreatePasskeys < ActiveRecord::Migration[8.1]
  def change
    create_table :passkeys do |t|
      t.references :user, null: false, foreign_key: true
      t.string :external_id, null: false
      t.string :public_key, null: false
      t.integer :sign_count, default: 0, null: false
      t.string :user_agent
      t.datetime :last_used_at

      t.timestamps
      t.index :external_id, unique: true
    end

    add_column :users, :passkey_handle, :string
    add_index :users, :passkey_handle, unique: true
  end
end
