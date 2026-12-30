class NightlyMaintenanceJob < ApplicationJob
  queue_as :default

  def perform
    DatabaseBackup.create!
    ErrorReport.prune
    PlayerReport.prune
    LineReading.prune
    ServerReading.prune
    Trip.prune
    TripSlot.prune
    SignInLink.expired.delete_all
    Photo.users_to_look_up.find_each { |user| GravatarJob.perform_later(user) } if Gravatar.enabled?
  end
end
