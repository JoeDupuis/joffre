module Game::StandInVote
  extend ActiveSupport::Concern

  STAND_IN_WAIT = 5.minutes

  def missing_player
    return unless unlimited? && in_progress?

    player = turn_player
    player unless player.nil? || player.user.bot? || player.away?
  end

  def stand_in_vote_opens_at
    (turn_started_at || updated_at) + STAND_IN_WAIT
  end

  def may_vote_for_stand_in?(player)
    missing = missing_player
    missing.present? && missing != player && !player.away?
  end

  def stand_in_votes
    players.where(voted_for_stand_in: true).count
  end

  def stand_in_votes_needed
    missing = missing_player
    around = players.includes(:user).reject { |player| player == missing || player.user.bot? || player.user.gone? || player.away? }
    around.size / 2 + 1
  end

  def vote_for_stand_in!(user, player_id)
    with_lock do
      voter = seat_for!(user)
      raise ArgumentError, "Not waiting for this player" unless may_vote_for_stand_in?(voter) && missing_player.id == player_id.to_i
      raise ArgumentError, "Too early to vote" if stand_in_vote_opens_at.future?

      voter.update!(voted_for_stand_in: true)
      ask_for_stand_in(voter) unless stand_in_if_agreed! || asked_for_stand_in?
    end
  end

  def withdraw_stand_in_vote!(user)
    with_lock { seat_for!(user).update!(voted_for_stand_in: false) }
  end

  def stand_in_if_agreed!
    votes = stand_in_votes
    missing = missing_player if votes.positive?
    return false unless missing && votes >= stand_in_votes_needed

    missing.update!(missed_turns: Player::AWAY_AFTER)
    forget_seats
    start_turn!
    TurnNoticeJob.perform_later(missing, :away)
    true
  end

  private

  def ask_for_stand_in(voter)
    update_columns(asked_for_stand_in: true)
    players.joins(:user).merge(User.humans).where.not(id: [ voter.id, missing_player.id ]).reject(&:away?).each do |player|
      StandInVoteAlertJob.perform_later(player, voter, missing_player)
    end
  end
end
