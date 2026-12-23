class CreateMoves < ActiveRecord::Migration[8.1]
  def change
    create_table :moves do |t|
      t.references :game, null: false, foreign_key: true, index: false
      t.references :player, foreign_key: true
      t.integer :number, null: false
      t.integer :kind, null: false
      t.json :state, null: false
      t.timestamps
      t.index [ :game_id, :number ], unique: true
    end

    add_column :players, :seen_move, :integer, default: 0, null: false
  end
end
