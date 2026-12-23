class BotTurnJob < ApplicationJob
  self.enqueue_after_transaction_commit = true

  queue_as :default
  limits_concurrency to: 1, key: ->(game) { game }
  discard_on ActiveJob::DeserializationError

  def perform(game)
    Bot.take_turn(game)
  end
end
