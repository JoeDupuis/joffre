class BanterJob < ApplicationJob
  queue_as :default
  discard_on ActiveJob::DeserializationError

  def perform(game, user:, phrase:)
    Bot::Banter.say(game, { user:, phrase: })
  end
end
