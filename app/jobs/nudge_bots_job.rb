class NudgeBotsJob < ApplicationJob
  self.traced = false

  queue_as :default

  def perform
    Game.where(status: [ :bidding, :playing ]).joins(:users).merge(User.bots).distinct.find_each do |game|
      BotTurnJob.perform_later(game) if game.turn_player&.user&.bot?
    end
  end
end
