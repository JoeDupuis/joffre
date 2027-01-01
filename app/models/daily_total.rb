class DailyTotal < ApplicationRecord
  KEY = "totals/daily.json"
  TIME_ZONE = Feature::TIME_ZONE
  WEEK = 7.days
  ERRORS = %w[ server browser ].freeze

  class << self
    def refresh
      today = Time.current.in_time_zone(TIME_ZONE).to_date
      unfinished = maximum(:date) || first_day
      (unfinished..today).each { |date| find_or_initialize_by(date:).count_day! }
      where(date: (unfinished - WEEK - 1)...unfinished).find_each(&:count_newcomers!)
    end

    def publish
      TraceBucket.put(KEY, { updated_at: Time.current.utc.iso8601, days: order(:date).map(&:row) }.to_json)
    end

    private

    def first_day
      (User.humans.minimum(:created_at) || Time.current).in_time_zone(TIME_ZONE).to_date
    end
  end

  def row
    { date:, **counts }
  end

  def count_day!
    count { |people| { **activity(people), **newcomers(people) } }
  end

  def count_newcomers!
    count { |people| newcomers(people) }
  end

  private

  def count
    counted = { everyone: User.humans, without_admins: User.humans.where(admin: false) }.to_h do |group, people|
      [ group.to_s, counts.fetch(group.to_s, {}).merge(yield(people).as_json) { |_, before, now| now.is_a?(Integer) ? [ before, now ].max : now } ]
    end
    update!(counts: counted)
  end

  def newcomers(people)
    arrived = people.where(created_at: day)
    return { sign_ups: arrived.count } unless hands_recorded?

    first_week = day.begin...midnight(date + 1 + WEEK)
    {
      sign_ups: arrived.count,
      came_back: PlayedMove.person.where(user: arrived, created_at: day.end...first_week.end).distinct.count(:user_id),
      finished_a_game: Player.where(user: arrived, game: Game.done.where(id: PlayedHand.where(updated_at: first_week).select(:game_id))).distinct.count(:user_id)
    }
  end

  def activity(people)
    { accounts: people.where(created_at: ...day.end).count, **play(people), **trouble(people), **devices(people) }
  end

  def play(people)
    return {} unless hands_recorded?

    hands = PlayedHand.played.where(updated_at: day)
    hands = hands.where(id: PlayedMove.person.where(played_hand: hands, user: people).select(:played_hand_id))
    shared = hands.where(id: PlayedMove.person.where(played_hand: hands).group(:played_hand_id).having("COUNT(DISTINCT seat) > 1").select(:played_hand_id))
    tables = shared.joins(:game).group("games.public").count
    {
      players: players_among(people, day),
      players_in_week: players_among(people, week),
      games: hands.distinct.count(:game_id),
      hands: hands.count,
      hands_with_friends: tables.fetch(false, 0),
      hands_with_strangers: tables.fetch(true, 0),
      **public_or_private(hands, people)
    }
  end

  def public_or_private(hands, people)
    games = hands.joins(:game).group("games.public").distinct.count(:game_id)
    players = PlayedMove.person.where(user: people, created_at: week).joins(played_hand: :game).group("games.public").distinct.count(:user_id)
    {
      public_games: games.fetch(true, 0),
      private_games: games.fetch(false, 0),
      public_players_in_week: players.fetch(true, 0),
      private_players_in_week: players.fetch(false, 0)
    }
  end

  def hands_recorded?
    PlayedHand.exists?(created_at: ...day.end)
  end

  def players_among(people, time)
    PlayedMove.person.where(user: people, created_at: time).distinct.count(:user_id)
  end

  def trouble(people)
    return {} unless ErrorEvent.exists?(created_at: ...day.end)

    events = ErrorEvent.joins(:error_report).where(created_at: day, error_reports: { kind: ERRORS })
    theirs = events.where(user: people).or(events.where(user: nil))
    { errors: theirs.count, problems: theirs.distinct.count(:error_report_id), players_with_errors: theirs.distinct.count(:user_id) }
  end

  def devices(people)
    return {} if day.end < 1.day.ago

    kinds = Session.where(user: people, updated_at: week.begin..).pluck(:user_id, :user_agent).map { |user_id, agent| [ user_id, Device.new(agent).kind ] }
    { devices_in_week: kinds.uniq.filter_map(&:last).tally.sort.to_h }
  end

  def day
    midnight(date)...midnight(date + 1)
  end

  def week
    midnight(date + 1 - WEEK)...midnight(date + 1)
  end

  def midnight(date)
    date.in_time_zone(TIME_ZONE)
  end
end
