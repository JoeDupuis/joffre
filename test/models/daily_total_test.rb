require "test_helper"

class DailyTotalTest < ActiveSupport::TestCase
  NOON = Time.find_zone(DailyTotal::TIME_ZONE).local(2026, 12, 20, 12)

  setup do
    User.update_all(created_at: NOON - 40.days)
    @people = %i[ one two stranger_one stranger_two ].map { |name| users(name) }
    @admin = users(:one).tap { |user| user.update!(admin: true) }
  end

  test "counts sign-ups by day in Vancouver" do
    late = Time.find_zone(DailyTotal::TIME_ZONE).local(2026, 12, 20, 23, 30)
    users(:two).update_columns(created_at: late)
    travel_to(late + 5.minutes) { DailyTotal.refresh }

    assert_equal 1, everyone(late)["sign_ups"]
    assert_equal User.humans.count, everyone(late)["accounts"]
    assert_equal 0, everyone(late - 1.day)["sign_ups"]
    assert_equal 41, DailyTotal.count
  end

  test "counts people, and hands with friends, with strangers and alone" do
    hand(@people, at: NOON)
    hand(@people.first(2), at: NOON, public: true)
    hand([ users(:two) ], at: NOON)
    hand([ @admin ], at: NOON)
    hand([ users(:two) ], at: NOON, status: :unfinished)
    hand([ users(:two) ], at: NOON - 3.days)
    travel_to(NOON + 1.hour) { DailyTotal.refresh }

    assert_equal({ "players" => 4, "players_in_week" => 4, "games" => 4, "hands" => 4, "hands_with_friends" => 1, "hands_with_strangers" => 1 }, everyone(NOON).slice("players", "players_in_week", "games", "hands", "hands_with_friends", "hands_with_strangers"))
    assert_equal [ 3, 3, 1, 1 ], DailyTotal.find_by(date: NOON.to_date).counts["without_admins"].values_at("players", "hands", "hands_with_friends", "hands_with_strangers")
    assert_equal 1, everyone(NOON - 1.day)["players_in_week"]
    assert_equal 0, everyone(NOON - 1.day)["players"]
    assert_not_includes everyone(NOON - 4.days), "players"
  end

  test "counts public and private games, even with only bots, and who played them in the week" do
    hand([ users(:two) ], at: NOON, public: true)
    hand([ users(:two) ], at: NOON)
    twice = hand(@people.first(2), at: NOON)
    hand([ users(:two) ], at: NOON, game: twice.game)
    hand([ @admin ], at: NOON)
    hand([ users(:stranger_one) ], at: NOON - 3.days, public: true)
    hand([ users(:stranger_two) ], at: NOON - 8.days, public: true)
    travel_to(NOON + 1.hour) { DailyTotal.refresh }

    fields = %w[ public_games private_games public_players_in_week private_players_in_week ]
    assert_equal [ 1, 3, 2, 2 ], everyone(NOON).values_at(*fields)
    assert_equal [ 1, 2, 2, 1 ], DailyTotal.find_by(date: NOON.to_date).counts["without_admins"].values_at(*fields)
  end

  test "counting a finished day again adds what it lacks and keeps the rest" do
    hand([ users(:two) ], at: NOON, public: true)
    users(:two).sessions.create!(user_agent: "Joffre/browser Mozilla/5.0", updated_at: NOON)
    travel_to(NOON) { DailyTotal.refresh }
    total = DailyTotal.find_by(date: NOON.to_date)
    before = total.counts
    total.update!(counts: before.transform_values { |counts| counts.except("public_games", "private_games") })
    travel_to(NOON + 5.days) { total.count_day! }

    assert_equal before, total.reload.counts
  end

  test "counts a slow hand on the day it ends" do
    travel_to(NOON) { DailyTotal.refresh }
    slow = hand([ users(:two) ], at: NOON - 2.days, status: :unfinished)
    slow.update_columns(status: :played, updated_at: NOON)
    travel_to(NOON + 1.hour) { DailyTotal.refresh }

    assert_equal 1, everyone(NOON)["hands"]
  end

  test "leaves finished days alone, except for what newcomers do in their first week" do
    users(:two).update_columns(created_at: NOON)
    hand([ users(:stranger_one) ], at: NOON)
    travel_to(NOON + 30.minutes) { DailyTotal.refresh }
    travel_to(NOON + 1.day) { DailyTotal.refresh }
    assert_equal 0, everyone(NOON)["came_back"]

    hand([ users(:two) ], at: NOON + 2.days, game_status: :done)
    hand([ users(:one) ], at: NOON + 1.hour)
    travel_to(NOON + 2.days) { DailyTotal.refresh }

    assert_equal [ 1, 1, 1, 1 ], everyone(NOON).values_at("sign_ups", "came_back", "finished_a_game", "players")
  end

  test "counts the last minutes of a newcomer's first week, even after missed days" do
    users(:two).update_columns(created_at: NOON)
    hand([ users(:one) ], at: NOON)
    travel_to(NOON) { DailyTotal.refresh }
    travel_to(NOON + 3.days) { DailyTotal.refresh }
    hand([ users(:two) ], at: NOON.midnight + 8.days - 2.minutes)
    travel_to(NOON + 12.days) { DailyTotal.refresh }

    assert_equal 1, everyone(NOON)["came_back"]
  end

  test "says nothing about coming back before hands were recorded" do
    hand([ users(:one) ], at: NOON)
    travel_to(NOON) { DailyTotal.refresh }

    assert_not_includes everyone(NOON - 1.day), "came_back"
    assert_includes everyone(NOON), "came_back"
  end

  test "keeps what was counted when a game, an account or an error is deleted" do
    users(:two).update_columns(created_at: NOON)
    strangers = hand(@people, at: NOON, public: true)
    travel_to(NOON) do
      ErrorReport.record(RuntimeError.new("a job"))
      DailyTotal.refresh
      before = everyone(NOON)
      strangers.game.destroy!
      ErrorReport.destroy_all
      users(:two).destroy!
      DailyTotal.refresh

      assert_equal before, everyone(NOON)
      assert_equal [ 1, 1, 0, 1, 1 ], before.values_at("sign_ups", "games", "hands_with_friends", "hands_with_strangers", "problems")
    end
  end

  test "gives a day its last count after midnight, and catches up on missed days" do
    travel_to(NOON) { DailyTotal.refresh }
    hand([ users(:two) ], at: NOON + 6.hours)
    hand([ users(:two) ], at: NOON + 1.day)
    travel_to(NOON + 2.days) { DailyTotal.refresh }

    assert_equal [ 1, 1, 0 ], [ NOON, NOON + 1.day, NOON + 2.days ].map { |time| everyone(time)["hands"] }
  end

  test "counts each person once per kind of device" do
    iphone = "Mozilla/5.0 (iPhone; CPU iPhone OS 26_5 like Mac OS X)"
    [ "Joffre/app #{iphone}", "Joffre/app #{iphone}", "Joffre/browser #{iphone}", "Mozilla/5.0 (Windows NT 10.0)", iphone ].each do |user_agent|
      users(:two).sessions.create!(user_agent:, updated_at: NOON)
    end
    users(:one).sessions.create!(user_agent: "Joffre/app Mozilla/5.0 (Linux; Android 16)", updated_at: NOON - 6.days)
    users(:one).sessions.create!(user_agent: "Joffre/ipad-app Mozilla/5.0 (Macintosh)", updated_at: NOON - 8.days)
    travel_to(NOON) { DailyTotal.refresh }

    assert_equal({ "Android app" => 1, "browser" => 1, "iPhone app" => 1, "unknown" => 1 }, everyone(NOON)["devices_in_week"])
    assert_not_includes everyone(NOON - 5.days), "devices_in_week"
  end

  test "counts errors without visitors and feedback" do
    travel_to(NOON) do
      ErrorReport.record(RuntimeError.new("a job"))
      ErrorReport.record_from_browser(name: "TypeError", user: users(:two))
      ErrorReport.record_from_browser(name: "TypeError", user: @admin)
      ErrorReport.record_from_browser(name: "Bot")
      ErrorReport.record_message(:idea, "More cards", user: users(:two))
      DailyTotal.refresh
    end

    counts = DailyTotal.find_by(date: NOON.to_date).counts
    assert_equal [ 3, 2 ], counts["everyone"].values_at("errors", "players_with_errors")
    assert_equal [ 2, 1 ], counts["without_admins"].values_at("errors", "players_with_errors")
  end

  test "writes nothing when nothing changed" do
    travel_to(NOON) { DailyTotal.refresh }
    travel_to(NOON + 5.minutes) { assert_no_changes(-> { DailyTotal.maximum(:updated_at) }) { DailyTotal.refresh } }
  end

  test "works with no account" do
    User.where(bot: false).update_all(bot: true)
    travel_to(NOON) { DailyTotal.refresh }
    assert_equal 0, everyone(NOON)["accounts"]
  end

  private

  def everyone(time)
    DailyTotal.find_by(date: time.in_time_zone(DailyTotal::TIME_ZONE).to_date).counts["everyone"]
  end

  def hand(people, at:, status: :played, public: false, game_status: :playing, game: nil)
    unless game
      game = Game.create!(name: "Counted", public:)
      people.each_with_index { |user, seat| game.players.create!(user:, owner: seat.zero?) }
      game.update_columns(status: game_status)
    end
    hand = game.played_hands.create!(number: game.played_hands.count + 1, status:, dealer: 0, rules: {}, scores: [ 0, 0 ], deal: [], created_at: at, updated_at: at)
    people.each_with_index { |user, seat| hand.moves.create!(number: seat, seat:, kind: :card, value: 1, actor: :person, user:, created_at: at) }
    hand.moves.create!(number: 9, seat: 3, kind: :card, value: 1, actor: :bot, created_at: at) if people.size < 4
    hand
  end
end
