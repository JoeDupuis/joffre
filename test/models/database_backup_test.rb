require "test_helper"

class DatabaseBackupTest < ActiveSupport::TestCase
  setup do
    @directory = Pathname(Dir.mktmpdir)
    DatabaseBackup.directory = @directory
  end

  teardown do
    DatabaseBackup.directory = nil
    FileUtils.remove_entry(@directory)
  end

  test "writes a readable copy of the database" do
    backup = DatabaseBackup.create!

    copy = SQLite3::Database.new(backup.path.to_s, readonly: true)
    assert_equal users(:one).name, copy.get_first_value("SELECT name FROM users WHERE id = ?", [ users(:one).id ])
    assert_empty @directory.glob("*.partial")
  ensure
    copy&.close
  end

  test "a failed backup leaves nothing behind" do
    backup = DatabaseBackup.new(@directory.join("broken.sqlite3"))
    backup.define_singleton_method(:verify!) { |_| raise "damaged" }

    assert_raises(RuntimeError) { backup.write! }

    assert_empty @directory.children
  end

  test "keeps the last 14" do
    names = (1..20).map { |day| format("2026-01-%02d-000000.sqlite3", day) }
    names.each { |name| @directory.join(name).write("") }

    DatabaseBackup.prune

    assert_equal names.last(14), DatabaseBackup.all.map { |backup| backup.path.basename.to_s }
  end

  test "nightly maintenance makes a backup" do
    NightlyMaintenanceJob.perform_now

    assert_equal 1, DatabaseBackup.all.size
  end
end
