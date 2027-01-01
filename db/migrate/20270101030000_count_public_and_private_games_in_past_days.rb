class CountPublicAndPrivateGamesInPastDays < ActiveRecord::Migration[8.1]
  def up
    DailyTotal.where(date: "2026-12-24"..).find_each(&:count_day!)
  end

  def down
  end
end
