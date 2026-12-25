class HurryJob < ApplicationJob
  self.enqueue_after_transaction_commit = true

  queue_as :default
  discard_on ActiveJob::DeserializationError

  def perform(game, turn)
    Bot::Banter.hurry(game, turn)
  end
end
