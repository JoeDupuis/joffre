class ReplaceTripDaysWithTripSlots < ActiveRecord::Migration[8.1]
  def change
    create_table :trip_slots do |t|
      t.datetime :time, null: false, index: { unique: true }
      t.json :buckets, null: false, default: {}
    end

    drop_table :trip_days do |t|
      t.date :date, null: false, index: { unique: true }
      t.json :buckets, null: false, default: {}
    end
  end
end
