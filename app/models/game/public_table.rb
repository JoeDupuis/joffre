module Game::PublicTable
  extend ActiveSupport::Concern

  COUNTDOWN = 10.seconds
  ANSWER_TIME = { "quick" => 30.seconds, "slow" => 1.hour }.freeze

  included do
    scope :for_everyone, -> { where(public: true) }
    scope :among_friends, -> { where(public: false) }

    after_update_commit :refresh_public_tables, if: -> { public? && saved_change_to_status? }
  end

  def name
    public? ? I18n.t("games.public.#{turn_limit}.name") : super
  end

  def asking?
    starts_at.present? && proposer.present?
  end

  def proposer
    players.proposed.first
  end

  def sit_down!(user)
    with_lock do
      raise ArgumentError, "Not an open table" unless public? && pending?

      player = players.create!(user:, waiting_at: Time.current)
      if players.count == Game::SEATS
        players.update_all(bots_answer: nil)
        schedule_start(COUNTDOWN)
      elsif asking?
        schedule_start(ANSWER_TIME.fetch(turn_limit))
      end
      alert_others(player, :arrival)
      player
    end
  end

  def propose_bots!(user)
    with_lock do
      raise ArgumentError, "Not an open table" unless public? && pending? && starts_at.nil?

      player = seat_for!(user)
      player.proposed!
      if players.one?
        settle_proposal!
      else
        schedule_start(ANSWER_TIME.fetch(turn_limit))
        alert_others(player, :proposal)
      end
    end
  end

  def answer_proposal!(user, agreed)
    with_lock do
      raise ArgumentError, "Nothing to answer" unless pending? && asking?

      player = seat_for!(user)
      raise ArgumentError, "Already answered" if player.bots_answer

      player.update!(bots_answer: agreed ? :agreed : :declined)
      settle_proposal! if players.unanswered.none?
    end
  end

  def start_if_due!
    with_lock do
      next unless public? && pending? && starts_at && starts_at <= Time.current

      asking? ? settle_proposal! : start_public_game!
    end
  end

  def give_up_seat!(user)
    with_lock do
      player = seat_for!(user)
      if pending?
        leave_waiting_table!(player)
      elsif in_progress?
        leave_public_game!(player)
      else
        raise ArgumentError, "Game is over"
      end
    end
  end

  def take_bot_seat!(user)
    with_lock do
      raise ArgumentError, "Not a public game" unless public? && in_progress?

      seat = players.joins(:user).merge(User.bots).order(:id).first
      raise ArgumentError, "No bot to replace" unless seat

      hand_seat!(seat, user)
      seat
    end
  end

  private

  def schedule_start(wait)
    update!(starts_at: wait.from_now)
    StartPublicGameJob.set(wait_until: starts_at).perform_later(self)
  end

  def settle_proposal!
    decliners = players.declined.includes(:user).order(:id).to_a
    if decliners.any?
      table = Game.create!(public: true, **slice(*Game::RULES))
      decliners.each { |player| player.move_to!(table) }
    end
    start_public_game!
  end

  def start_public_game!
    players.unanswered.each { |player| player.update!(missed_turns: Player::AWAY_AFTER) } if asking? && quick?
    seat_bots!(Game::SEATS) unless seating.full?
    players.reload.sample.update!(dealer: true)
    update!(status: :bidding, starts_at: nil)
  end

  def leave_waiting_table!(player)
    called_off = player.proposed? || (starts_at && !asking?)
    player.destroy!
    return destroy! if players.none?

    if called_off
      players.each { |other| other.update!(bots_answer: nil) }
      update!(starts_at: nil)
    elsif asking? && players.unanswered.none?
      settle_proposal!
    end
  end

  def leave_public_game!(player)
    raise ArgumentError, "Not a public game" unless public?

    if other_humans(player).any?
      hand_seat!(player, Bot.free_for(self))
    else
      player.update!(hidden: true)
      update!(status: :ended)
    end
  end

  def alert_others(player, kind)
    players.where.not(id: player.id).each { |other| PublicTableAlertJob.perform_later(other, kind.to_s, player.user) }
  end

  def refresh_public_tables
    broadcast_refresh_later_to(:public_tables)
  end
end
