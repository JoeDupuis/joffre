class CreateTrips < ActiveRecord::Migration[8.1]
  def change
    create_table :trips do |t|
      t.string :request_id, null: false, index: { unique: true }
      t.datetime :time, null: false, index: true
      t.string :turbo, index: true
      t.boolean :redirect, null: false, default: false
      t.boolean :counted, null: false, default: false
      t.json :server, null: false, default: {}
    end

    create_table :trip_days do |t|
      t.date :date, null: false, index: { unique: true }
      t.json :buckets, null: false, default: {}
    end
  end
end
