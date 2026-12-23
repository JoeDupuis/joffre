class NightlyMaintenanceJob < ApplicationJob
  queue_as :default

  def perform
    DatabaseBackup.create!
    ErrorReport.prune
  end
end
