class EndAbandonedGamesJob < ApplicationJob
  queue_as :default

  def perform
    Game.where(status: [ :bidding, :playing ]).find_each do |game|
      game.with_lock { game.end_if_agreed! || game.stand_in_if_agreed! }
    end
  end
end
