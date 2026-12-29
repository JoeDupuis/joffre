class LineReading < ApplicationRecord
  KEPT = 30.days
  COLUMNS = %w[ time typical_ms worst_ms checks lost ].freeze

  def self.keep(time, results)
    answered = results.compact.sort
    create!(time:, checks: results.size, lost: results.size - answered.size, typical_ms: answered[answered.size / 2], worst_ms: answered.last)
  end

  def self.rows(every:)
    step = ServerReading.step_of(every)
    where(time: KEPT.ago..).group(step).order(step)
      .pluck(step, arel_table[:typical_ms].average, arel_table[:worst_ms].maximum, arel_table[:checks].sum, arel_table[:lost].sum)
      .map { |time, typical, worst, checks, lost| [ time, typical&.to_f&.round(1), worst&.to_f&.round(1), checks, lost ] }
  end

  def self.prune
    where(time: ...KEPT.ago).delete_all
  end
end
