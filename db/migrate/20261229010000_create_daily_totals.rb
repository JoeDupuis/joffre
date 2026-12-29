class CreateDailyTotals < ActiveRecord::Migration[8.1]
  def change
    create_table :daily_totals do |t|
      t.date :date, null: false, index: { unique: true }
      t.json :counts, null: false, default: {}

      t.timestamps
    end
  end
end
