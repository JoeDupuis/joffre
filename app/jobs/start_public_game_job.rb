class StartPublicGameJob < ApplicationJob
  self.enqueue_after_transaction_commit = true

  queue_as :default
  discard_on ActiveJob::DeserializationError

  def perform(game)
    game.start_if_due!
  end
end
