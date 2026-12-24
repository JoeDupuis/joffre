class CreatePlayedHands < ActiveRecord::Migration[8.1]
  def change
    create_table :played_hands do |t|
      t.references :game, foreign_key: { on_delete: :nullify }
      t.integer :number, null: false
      t.integer :status, default: 0, null: false
      t.integer :dealer, null: false
      t.json :rules, null: false
      t.json :scores, null: false
      t.json :deal, null: false
      t.integer :declarer
      t.integer :contract
      t.json :points
      t.timestamps
    end

    create_table :played_moves do |t|
      t.references :played_hand, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :user, foreign_key: { on_delete: :nullify }
      t.integer :number, null: false
      t.integer :seat, null: false
      t.integer :kind, null: false
      t.integer :value
      t.integer :actor, null: false
      t.integer :bot_version
      t.datetime :created_at, null: false
      t.index [ :played_hand_id, :number ], unique: true
    end
  end
end
