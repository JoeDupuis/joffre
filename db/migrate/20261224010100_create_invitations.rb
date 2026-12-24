class CreateInvitations < ActiveRecord::Migration[8.1]
  def change
    create_table :invitations do |t|
      t.references :game, null: false, foreign_key: true, index: false
      t.references :user, null: false, foreign_key: true
      t.references :inviter, null: false, foreign_key: { to_table: :users }
      t.integer :team, null: false
      t.integer :status, null: false, default: 0
      t.timestamps
    end
    add_index :invitations, [ :game_id, :user_id ], unique: true
  end
end
