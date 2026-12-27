class Changelog
  FOLDER = Rails.root.join("config/changelog")

  Day = Data.define(:date, :changes)

  def self.days(folder = FOLDER)
    files = folder.glob("*.yml").sort.reverse.group_by { |file| Date.iso8601(file.basename.to_s.first(10)) }
    files.map { |date, group| Day.new(date:, changes: group.flat_map { |file| YAML.safe_load_file(file) }) }
  end
end
