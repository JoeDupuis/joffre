class NightlyMaintenanceJob < ApplicationJob
  queue_as :default

  def perform
    DatabaseBackup.create!
    ErrorReport.prune
    SignInLink.expired.delete_all
  end
end
