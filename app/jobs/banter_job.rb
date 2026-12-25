class BanterJob < ApplicationJob
  queue_as :default
  discard_on ActiveJob::DeserializationError

  def perform(game, user:, phrase:, hand_number: nil)
    Bot::Banter.say(game, { user:, phrase:, hand_number: }.compact)
  end
end
