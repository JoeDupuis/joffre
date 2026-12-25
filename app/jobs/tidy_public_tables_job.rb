class TidyPublicTablesJob < ApplicationJob
  self.traced = false

  queue_as :default

  def perform
    Matchmaking.new.tidy!
  end
end
