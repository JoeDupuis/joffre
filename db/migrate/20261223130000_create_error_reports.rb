class CreateErrorReports < ActiveRecord::Migration[8.1]
  def change
    create_table :error_reports do |t|
      t.string :fingerprint, null: false, index: { unique: true }
      t.string :error_class, null: false
      t.text :message
      t.text :backtrace
      t.string :source
      t.integer :occurrences, null: false, default: 0
      t.datetime :last_occurred_at, null: false
      t.timestamps
    end
  end
end
