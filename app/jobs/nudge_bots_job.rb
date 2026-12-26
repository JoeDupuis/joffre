class NudgeBotsJob < ApplicationJob
  self.traced = false

  queue_as :default

  def perform
    games = Game.where(status: [ :bidding, :playing ])
    with_bots = Player.joins(:user).merge(User.bots).select(:game_id)
    with_stand_ins = Player.where(missed_turns: Player::AWAY_AFTER..).select(:game_id)
    games.where(id: with_bots).or(games.where(id: with_stand_ins)).or(games.where.not(turn_limit: :unlimited)).find_each(&:nudge!)
  end
end
