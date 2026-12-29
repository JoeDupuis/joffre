class CreateServerReadings < ActiveRecord::Migration[8.1]
  def change
    create_table :server_readings do |t|
      t.datetime :time, null: false, index: { unique: true }
      t.float :cpu
      t.float :memory
      t.float :drive_wait_ms
      t.float :drive_stuck_ms
      t.float :drive_full
      t.json :counters, null: false, default: {}
    end
  end
end
