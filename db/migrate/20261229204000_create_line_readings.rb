class CreateLineReadings < ActiveRecord::Migration[8.1]
  def change
    create_table :line_readings do |t|
      t.datetime :time, null: false, index: true
      t.float :typical_ms
      t.float :worst_ms
      t.integer :checks, null: false
      t.integer :lost, null: false
    end
  end
end
