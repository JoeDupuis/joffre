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

  test "every file is named after its day" do
    Dir.children(Changelog::FOLDER).each { |name| assert_match(/\A\d{4}-\d{2}-\d{2}(-[a-z0-9-]+)?\.yml\z/, name) }
  end
end
