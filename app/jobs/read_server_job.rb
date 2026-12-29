class ReadServerJob < ApplicationJob
  self.traced = false

  queue_as :default
  limits_concurrency to: 1, key: "server_reading", on_conflict: :discard

  def perform
    ServerReading.take
  end
end
