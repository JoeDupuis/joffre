class DatabaseBackup
  KEPT = 14

  attr_reader :path

  class << self
    attr_writer :directory

    def directory
      @directory ||= Rails.root.join("storage/backups")
    end

    def all
      directory.glob("*.sqlite3").sort.map { |path| new(path) }
    end

    def create!
      directory.mkpath
      backup = new(directory.join("#{Time.current.utc.strftime("%Y-%m-%d-%H%M%S")}.sqlite3"))
      backup.write!
      prune
      backup
    end

    def prune
      directory.glob("*.partial").each(&:delete)
      all[...-KEPT].to_a.each(&:delete)
    end
  end

  def initialize(path)
    @path = path
  end

  def write!
    partial = path.sub_ext(".partial")
    source = SQLite3::Database.new(ActiveRecord::Base.connection_db_config.database, readonly: true)
    source.busy_timeout = 10_000
    source.execute("VACUUM INTO ?", [ partial.to_s ])
    verify!(partial)
    partial.rename(path)
  ensure
    source&.close
    partial&.delete if partial&.exist?
  end

  def created_at
    path.mtime.in_time_zone
  end

  def size
    path.size
  end

  def delete
    path.delete
  end

  private

  def verify!(file)
    copy = SQLite3::Database.new(file.to_s, readonly: true)
    result = copy.get_first_value("PRAGMA integrity_check")
    raise "Backup is damaged: #{result}" unless result == "ok"
  ensure
    copy&.close
  end
end
