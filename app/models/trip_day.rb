class TripDay < ApplicationRecord
  KEY = "totals/trips.json"
  PUBLISHED = 30.days
  WIDTH = 1.05
  COLUMNS = [ "bucket", "requests", "total", *Trip::STEPS ].freeze

  def self.publish
    days = where(date: PUBLISHED.ago.to_date..).order(:date).map { |day| { date: day.date, rows: day.rows } }
    TraceBucket.put(KEY, { updated_at: Time.current.utc.iso8601, columns: COLUMNS, days: }.to_json)
  end

  def self.bucket_of(ms)
    (Math.log([ ms, 1 ].max) / Math.log(WIDTH)).floor
  end

  def add(trips)
    sums = buckets.dup
    trips.each do |steps|
      total = steps.values.sum
      name = self.class.bucket_of(total).to_s
      now = [ 1, total, *steps.values_at(*Trip::STEPS) ]
      sums[name] = (sums[name] || Array.new(now.size, 0)).zip(now).map { |before, more| (before + more).round(1) }
    end
    update!(buckets: sums)
  end

  def rows
    buckets.map { |bucket, sums| [ bucket.to_i, *sums ] }.sort_by(&:first)
  end
end
