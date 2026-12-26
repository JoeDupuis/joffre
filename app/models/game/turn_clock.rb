module Game::TurnClock
  extend ActiveSupport::Concern

  TURN_TIMES = { "quick" => 5.minutes, "relaxed" => 10.minutes, "slow" => 1.day }.freeze
  RESTART_GRACE = 1.minute
  REMINDER = 3.hours

  class TooLate < ArgumentError; end

  class OldTurn < ArgumentError
    def initialize(message = I18n.t("games.plays.old_screen"))
      super
    end
  end

  included do
    enum :turn_limit, { unlimited: 0, quick: 1, slow: 2, relaxed: 3 }, validate: true
  end

  def turn_time
    TURN_TIMES[turn_limit]
  end

  def short_turns?
    quick? || relaxed?
  end

  def bot_turn?
    player = turn_player
    return false if player.nil? || everyone_away?

    player.user.bot? || player.away? || (turn_ends_at&.past? && !Maintenance.on?) || false
  end

  def everyone_away?
    humans = players.joins(:user).merge(User.humans).to_a
    humans.any? && humans.all?(&:away?)
  end

  def start_turn!(just_played: nil)
    player = turn_player
    timed = turn_time && player && !player.user.bot? && !player.away?
    update_columns(turn_started_at: Time.current, asked_for_stand_in: false, turn_ends_at: (turn_time.after([ Move.on_screen_at(self), Time.current ].max) if timed))
    players.where(voted_for_stand_in: true).update_all(voted_for_stand_in: false)

    if bot_turn?
      BotTurnJob.perform_later(self)
    elsif player && !player.away?
      alert_to_turn(player, just_played: player == just_played)
      set_alarms(player) if timed
      Bot::Banter.wait_for(self)
    end
  end

  def welcome_back!(user)
    with_lock do
      player = seat_for!(user)
      return unless player.away?

      waiting = everyone_away?
      player.update_columns(missed_turns: 0)
      forget_seats
      start_turn!(just_played: player) if in_progress? && (waiting || turn_player == player)
    end
    announce_move
  end

  def nudge!
    extended = with_lock { allow_for_restart! }
    announce_move if extended
    BotTurnJob.perform_later(self) if bot_turn?
  end

  def push_back_turn!(pause)
    with_lock do
      next unless in_progress? && turn_ends_at

      update_columns(turn_ends_at: turn_ends_at + pause)
      set_alarms(turn_player)
    end
  end

  private

  def alert_to_turn(player, just_played:)
    return TurnNotificationJob.perform_later(player) unless just_played

    TurnNotificationJob.set(wait: TurnNotificationJob::RECHECK_AFTER).perform_later(player, turn_key)
  end

  def allow_for_restart!
    ready = Rails.configuration.x.booted_at + RESTART_GRACE
    return false unless in_progress? && turn_ends_at && turn_ends_at < ready

    update_columns(turn_ends_at: ready)
    TurnTimeoutJob.set(wait_until: ready).perform_later(self)
    true
  end

  def set_alarms(player)
    TurnTimeoutJob.set(wait_until: turn_ends_at).perform_later(self)
    return unless slow? && REMINDER.before(turn_ends_at).future?

    TurnNoticeJob.set(wait_until: REMINDER.before(turn_ends_at)).perform_later(player, :reminder, turn_ends_at)
  end

  def check_bot_may_play!(player)
    raise TooLate, "This turn is not the bot's to play" unless turn_player == player && bot_turn?
  end

  def check_turn!(turn)
    raise OldTurn if turn && turn != turn_number
  end

  def count_turn!(player, by_bot:)
    return if player.user.bot?

    seat = players.find(player.id)
    seat.update_columns(missed_turns: by_bot ? seat.missed_turns + 1 : 0)
    forget_seats
    TurnNoticeJob.perform_later(seat, :away) if seat.missed_turns == Player::AWAY_AFTER
  end

  def forget_seats
    @ordered_players = nil
  end
end
