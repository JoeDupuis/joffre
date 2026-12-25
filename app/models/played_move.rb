class PlayedMove < ApplicationRecord
  belongs_to :played_hand
  belongs_to :user, optional: true

  enum :kind, { bid: 0, card: 1 }
  enum :actor, { person: 0, bot: 1, stand_in: 2 }

  def self.actor_for(player, by_bot:)
    return :bot if player.user.bot?

    by_bot ? :stand_in : :person
  end

  def record
    {
      number:, seat:, kind:,
      value: card? ? Card.name_of(value) : value,
      user: user_id,
      actor:, bot_version:, bot_level:, bot_style:,
      time: created_at.utc.iso8601(3)
    }.compact
  end
end
