class TidyPublicTablesJob < ApplicationJob
  self.traced = false

  queue_as :default

  def perform
    Matchmaking.all.each(&:tidy!)
  end
end
