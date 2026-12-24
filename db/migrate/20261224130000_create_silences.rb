class CreateSilences < ActiveRecord::Migration[8.1]
  def change
    create_table :silences do |t|
      t.references :user, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :other, null: false, foreign_key: { to_table: :users, on_delete: :cascade }
      t.boolean :blocked, null: false, default: false
      t.timestamps
      t.index [ :user_id, :other_id ], unique: true
    end
  end
end
