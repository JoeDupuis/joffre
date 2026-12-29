class ServerReading < ApplicationRecord
  KEY = "totals/server.json"
  KEPT = 30.days
  STEP = 15.minutes
  LONGEST_GAP = 10.minutes
  MEASURES = %w[ cpu memory drive_wait_ms drive_stuck_ms drive_full ].freeze

  class << self
    def take
      machine = Machine.new
      time = Time.current
      counters = machine.counters
      before = where(time: LONGEST_GAP.ago(time)...time).order(:time).last
      create!(time:, counters:, memory: machine.memory, drive_full: machine.drive_full, **(before ? changes(before.counters, counters, time - before.time) : {}))
    end

    def prune
      where(time: ...KEPT.ago).delete_all
    end

    def publish
      TraceBucket.put(KEY, { updated_at: Time.current.utc.iso8601, step: STEP.to_i, columns: [ "time", *MEASURES.flat_map { |name| [ name, "#{name}_worst" ] } ], rows:, line: { columns: LineReading::COLUMNS, rows: LineReading.rows(every: STEP) } }.to_json)
    end

    def rows
      step = step_of(STEP)
      worst = MEASURES.flat_map { |name| [ arel_table[name].average, arel_table[name].maximum ] }
      where(time: KEPT.ago..).group(step).order(step).pluck(step, *worst).map { |time, *values| [ time, *values.map { |value| value&.to_f&.round(1) } ] }
    end

    def step_of(length)
      Arel.sql("CAST(strftime('%s', time) AS INTEGER) / #{length.to_i} * #{length.to_i}")
    end

    private

    def changes(before, now, seconds)
      change = now.to_h { |name, value| [ name, before[name.to_s] && value - before[name.to_s] ] }
      return {} if change.values.compact.any?(&:negative?)

      {
        cpu: share(change[:cpu_busy], change[:cpu_total], 100),
        drive_wait_ms: share(change[:write_ms], change[:writes]),
        drive_stuck_ms: share(change[:stuck_us], seconds * 1000, 60)
      }
    end

    def share(part, whole, times = 1)
      times * part.fdiv(whole) if part && whole&.positive?
    end
  end
end
