class TripSlot < ApplicationRecord
  KEY = "totals/waits.json"
  KEPT = 30.days
  LENGTH = 10.minutes
  PUBLISHED = { LENGTH => 7.days, 1.hour => KEPT }.freeze
  WIDTH = 1.05
  AROUND = { 50 => 0.45..0.55, 90 => 0.88..0.92, 95 => 0.93..0.97, 99 => 0.985..0.995 }.freeze
  FEWEST = { 50 => 20, 90 => 50, 95 => 50, 99 => 100 }.freeze
  COLUMNS = [ "time", "percentile", "requests", "total", *Trip::STEPS ].freeze

  class << self
    def add(time, trips)
      find_or_initialize_by(time: start_of(time, LENGTH)).add(trips)
    end

    def start_of(time, length)
      Time.zone.at(time.to_i / length.to_i * length.to_i)
    end

    def publish
      TraceBucket.put(KEY, { updated_at: Time.current.utc.iso8601, columns: COLUMNS, rows: PUBLISHED.to_h { |length, period| [ length.to_i, rows(length, since: period.ago) ] } }.to_json)
    end

    def prune
      where(time: ...KEPT.ago).delete_all
    end

    def bucket_of(ms)
      (Math.log([ ms, 1 ].max) / Math.log(WIDTH)).floor
    end

    def merge(all)
      all.reduce { |merged, buckets| merged.merge(buckets) { |_, one, other| one.zip(other).map(&:sum) } }
    end

    private

    def rows(length, since:)
      where(time: start_of(since, length)..).order(:time).pluck(:time, :buckets).group_by { |time, _| start_of(time, length) }.flat_map do |time, slots|
        around(merge(slots.map(&:last))).map { |percentile, requests, steps| [ time.to_i, percentile, requests, *steps ] }
      end
    end

    def around(buckets)
      sorted = buckets.sort_by { |bucket, _| bucket.to_i }.map(&:last)
      requests = sorted.sum(&:first)
      AROUND.filter_map do |percentile, band|
        [ percentile, requests, average(sorted, requests * band.begin, requests * band.end) ] if requests >= FEWEST[percentile]
      end
    end

    def average(sorted, first, last)
      passed = 0
      sums = Array.new(Trip::STEPS.size + 1, 0)
      sorted.each do |size, *times|
        share = [ passed + size, last ].min - [ passed, first ].max
        passed += size
        sums = sums.zip(times).map { |sum, time| sum + time * share.fdiv(size) } if share.positive?
      end
      sums.map { |sum| (sum / (last - first)).round }
    end
  end

  def add(trips)
    new = trips.map do |steps|
      total = steps.values.sum
      { self.class.bucket_of(total).to_s => [ 1, total, *steps.values_at(*Trip::STEPS) ] }
    end
    update!(buckets: self.class.merge([ buckets, *new ]).transform_values { |sums| sums.map { |sum| sum.round(1) } })
  end
end
