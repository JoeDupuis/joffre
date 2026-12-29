class LineReading < ApplicationRecord
  KEPT = 30.days

  def self.keep(time, results)
    answered = results.compact.sort
    create!(time:, checks: results.size, lost: results.size - answered.size, typical_ms: answered[answered.size / 2], worst_ms: answered.last)
  end

  def self.prune
    where(time: ...KEPT.ago).delete_all
  end
end
