class CreateMessages < ActiveRecord::Migration[8.1]
  def change
    create_table :messages do |t|
      t.references :game, null: false, foreign_key: true, index: false
      t.references :user, null: false, foreign_key: true
      t.string :body
      t.string :phrase
      t.integer :hand_number
      t.string :token

      t.timestamps
      t.index [ :game_id, :id ]
      t.index [ :game_id, :user_id, :token ], unique: true
    end

    add_column :players, :read_message, :integer, default: 0, null: false
  end
end
