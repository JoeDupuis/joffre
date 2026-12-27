require "test_helper"

class ChangelogTest < ActiveSupport::TestCase
  test "days come newest first and every change is written in both languages" do
    days = Changelog.days

    assert_equal days.map(&:date).uniq.sort.reverse, days.map(&:date)
    days.each do |day|
      assert day.changes.any?, day.date
      day.changes.each do |change|
        assert_equal %w[ en fr ], change.keys.sort
        assert change.values.all?(&:present?), change
      end
    end
  end

  test "changes within a day come newest first" do
    Dir.mktmpdir do |folder|
      { "2026-01-01-0905-zebra" => "first", "2026-01-01-1430-apple" => "second", "2026-01-02-0000-mango" => "third" }.each do |name, text|
        File.write(File.join(folder, "#{name}.yml"), [ { "en" => text, "fr" => text } ].to_yaml)
      end

      days = Changelog.days(Pathname(folder))

      assert_equal [ %w[ third ], %w[ second first ] ], days.map { |day| day.changes.pluck("en") }
    end
  end

  test "every file is named after the Vancouver day and time it was added" do
    Dir.children(Changelog::FOLDER).each do |name|
      assert_match(/\A\d{4}-\d{2}-\d{2}-([01]\d|2[0-3])[0-5]\d-[a-z][a-z0-9-]*\.yml\z/, name)
      added_at = Time.strptime("#{name.first(15)} -0700", "%Y-%m-%d-%H%M %z")
      assert_operator added_at, :<=, 10.minutes.from_now, "#{name} is in the future, use Vancouver time"
    end
  end
end
