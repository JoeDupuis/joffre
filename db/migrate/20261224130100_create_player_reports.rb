class CreatePlayerReports < ActiveRecord::Migration[8.1]
  def change
    create_table :player_reports do |t|
      t.references :reporter, foreign_key: { to_table: :users, on_delete: :nullify }
      t.references :reported, foreign_key: { to_table: :users, on_delete: :nullify }
      t.references :game, foreign_key: { on_delete: :nullify }
      t.string :reporter_name, null: false
      t.string :reported_name, null: false
      t.integer :reason, null: false
      t.text :details
      t.json :messages, null: false, default: []
      t.datetime :handled_at
      t.timestamps
    end
  end
end
