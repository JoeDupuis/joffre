class RecordWhoHitEachError < ActiveRecord::Migration[8.1]
  def change
    add_column :error_reports, :kind, :integer, default: 0, null: false
    add_column :error_reports, :alerted_at, :datetime
    up_only { execute "UPDATE error_reports SET alerted_at = last_occurred_at" }
    add_column :users, :error_key_digest, :string
    add_index :users, :error_key_digest, unique: true

    create_table :error_events do |t|
      t.references :error_report, null: false, foreign_key: { on_delete: :cascade }
      t.references :user, foreign_key: { on_delete: :nullify }
      t.references :game, foreign_key: { on_delete: :nullify }
      t.text :message
      t.text :backtrace
      t.string :page
      t.string :user_agent
      t.string :screen
      t.string :release
      t.string :request_id
      t.json :steps, null: false, default: []
      t.timestamps
      t.index :request_id
    end
  end
end
