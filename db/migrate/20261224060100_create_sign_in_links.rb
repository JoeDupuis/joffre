class CreateSignInLinks < ActiveRecord::Migration[8.1]
  def change
    create_table :sign_in_links do |t|
      t.references :user, null: false, foreign_key: true, index: { unique: true }
      t.string :token_digest, null: false
      t.datetime :expires_at, null: false

      t.timestamps
      t.index :token_digest, unique: true
    end
  end
end
