require "test_helper"

class MatchmakingTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  setup do
    @quick = Matchmaking.new("quick")
    @slow = Matchmaking.new("slow")
    @ana, @bo, @cy, @di, @ed = users(:one, :two, :no_friends, :stranger_one, :stranger_two)
  end

  test "the first person opens a table and the next ones sit there" do
    table = @quick.seat!(@ana)

    assert_predicate table, :public?
    assert_predicate table, :quick?
    assert_equal table, @quick.seat!(@bo)
    assert_equal table, @quick.seat!(@bo)
    assert_equal 2, @quick.waiting_for(@ed)
    assert_equal 0, @slow.waiting_for(@ed)
    assert_not_equal table, @slow.seat!(@cy)
  end

  test "unknown paces are refused" do
    assert_raises(ArgumentError) { Matchmaking.new("unlimited") }
    assert_raises(ArgumentError) { Matchmaking.new(nil) }
  end

  test "four people start after a short countdown" do
    table = fill(@ana, @bo, @cy, @di)

    assert_in_delta Game::PublicTable::COUNTDOWN.from_now, table.starts_at, 2
    table.start_if_due!
    assert_predicate table, :pending?

    travel(Game::PublicTable::COUNTDOWN + 1.second) { table.start_if_due! }
    assert_predicate table.reload, :bidding?
    assert_equal 32, table.cards.count
    assert_equal 1, table.players.dealer.count
    assert_nil table.owner
  end

  test "someone who gives up their seat during the countdown calls it off" do
    table = fill(@ana, @bo, @cy, @di)
    @quick.give_up_seat!(table, @bo)

    assert_nil table.reload.starts_at
    travel(1.minute) { table.start_if_due! }
    assert_predicate table.reload, :pending?
    assert_equal table, @quick.seat!(@ed)
    assert_not_nil table.reload.starts_at
  end

  test "alone, starting with bots starts at once" do
    table = @quick.seat!(@ana)
    table.propose_bots!(@ana)

    assert_predicate table.reload, :bidding?
    assert_equal 3, table.users.bots.count
  end

  test "the game starts as soon as everyone says yes" do
    table = fill(@ana, @bo, @cy)
    table.propose_bots!(@ana)
    @quick.answer!(table, @bo, true)
    assert_predicate table.reload, :pending?
    @quick.answer!(table, @cy, true)

    assert_predicate table.reload, :bidding?
    assert_equal 1, table.users.bots.count
    assert table.players.none?(&:away?)
  end

  test "someone who would rather wait keeps waiting at another table" do
    table = fill(@ana, @bo)
    table.propose_bots!(@ana)
    @quick.answer!(table, @bo, false)

    assert_predicate table.reload, :bidding?
    assert_equal 3, table.users.bots.count
    assert_not_includes table.users, @bo
    assert_equal [ @bo ], @quick.table_of(@bo).users.to_a
    assert_equal 1, @quick.waiting_for(@ed)
  end

  test "with no answer at a live table a bot plays for the silent one" do
    table = fill(@ana, @bo)
    table.propose_bots!(@ana)
    travel(31.seconds) { table.start_if_due! }

    assert_predicate table.reload, :bidding?
    assert_predicate table.players.find_by(user: @bo), :away?
    assert_not_predicate table.players.find_by(user: @ana), :away?
  end

  test "with no answer at a slow table the silent one just takes their turns" do
    table = @slow.seat!(@ana)
    @slow.seat!(@bo)
    table.reload.propose_bots!(@ana)
    travel(31.minutes) { table.start_if_due! }
    assert_predicate table.reload, :pending?
    travel(61.minutes) { table.start_if_due! }

    assert_predicate table.reload, :bidding?
    assert_not_predicate table.players.find_by(user: @bo), :away?
  end

  test "a fourth person ends the question and starts the countdown" do
    table = fill(@ana, @bo, @cy)
    table.propose_bots!(@ana)
    @quick.seat!(@di)

    assert_not_predicate table.reload, :asking?
    assert_in_delta 10.seconds.from_now, table.starts_at, 2
  end

  test "someone new gets time to answer too" do
    table = fill(@ana, @bo)
    table.propose_bots!(@ana)
    travel 25.seconds
    @quick.seat!(@cy)

    travel 10.seconds
    table.start_if_due!
    assert_predicate table.reload, :pending?
  end

  test "the question goes away with the one who asked" do
    table = fill(@ana, @bo, @cy)
    table.propose_bots!(@ana)
    @quick.answer!(table, @bo, true)
    @quick.give_up_seat!(table, @ana)

    assert_nil table.reload.starts_at
    assert table.players.none?(&:bots_answer)
  end

  test "only one question at a time, and one answer each" do
    table = fill(@ana, @bo, @cy)
    table.propose_bots!(@ana)

    assert_raises(ArgumentError) { table.propose_bots!(@bo) }
    assert_raises(ArgumentError) { table.decline_bots!(@ana) }
    table.agree_to_bots!(@bo)
    assert_raises(ArgumentError) { table.decline_bots!(@bo) }
    assert_raises(ArgumentError) { table.agree_to_bots!(@ed) }
  end

  test "the last person to give up their seat closes the table" do
    table = @quick.seat!(@ana)
    @quick.give_up_seat!(table, @ana)

    assert_not Game.exists?(table.id)
  end

  test "a live seat is freed when its page has been closed for a while" do
    table = fill(@di, @cy)
    travel 4.minutes
    table.players.find_by(user: @cy).still_waiting!

    assert_equal 1, @quick.waiting_for(@ed)
    @quick.tidy!
    assert_equal [ @cy ], table.reload.users.to_a
  end

  test "someone with alerts keeps their live seat longer but is not counted" do
    table = @quick.seat!(@ana)
    travel 10.minutes

    assert_equal 0, @quick.waiting_for(@ed)
    assert_equal table, @quick.seat!(@di)
    travel 25.minutes
    @quick.tidy!
    assert_not Game.exists?(table.id)
  end

  test "a slow seat waits without the page" do
    @slow.seat!(@ana)
    @ana.update!(last_active_at: Time.current)
    travel 2.days
    @slow.tidy!

    assert_equal 1, @slow.waiting_for(@ed)
  end

  test "half empty tables come together" do
    full = fill(@ana, @bo, @cy, @di)
    other = @quick.seat!(@ed)
    assert_not_equal full, other
    @quick.give_up_seat!(full, @ana)

    assert_predicate other.reload, :ended?
    assert_equal full, @quick.table_of(@ed)
    assert_equal full, @ed.public_game("quick")
    assert_not_nil full.reload.starts_at

    travel 2.hours
    @quick.tidy!
    assert_not Game.exists?(other.id)
  end

  test "a new person takes a bot's seat when nobody is waiting" do
    game = bot_game
    assert @quick.bot_seat_for?(@bo)

    assert_equal game, @quick.seat!(@bo)
    assert_equal 2, game.reload.users.bots.count
    assert_equal 8, game.players.find_by(user: @bo).cards.count
  end

  test "waiting people come before bots' seats" do
    game = bot_game
    table = Game.create!(public: true, turn_limit: :quick)
    table.sit_down!(@bo)

    assert_equal table, @quick.seat!(@cy)
    assert_equal 3, game.users.bots.count
  end

  test "a bot's seat in a live game comes before a table nobody is looking at" do
    abandoned = @quick.seat!(@bo)
    travel 10.minutes
    game = Game.create!(public: true, turn_limit: :quick)
    game.sit_down!(@ana)
    game.propose_bots!(@ana)
    game.players.find_by(user: @ana).seen!

    assert_equal 0, @quick.waiting_for(@di)
    assert_equal game, @quick.seat!(@di)
    assert_equal [ @bo ], abandoned.reload.users.to_a
  end

  test "a slow game its last person stopped playing takes nobody new" do
    game = @slow.seat!(@ana)
    game.propose_bots!(@ana)
    assert @slow.bot_seat_for?(@bo)
    game.players.find_by(user: @ana).update!(missed_turns: Player::AWAY_AFTER)

    assert_not @slow.bot_seat_for?(@bo)
  end

  test "two people who would rather wait keep waiting together" do
    table = fill(@ana, @bo, @cy)
    table.propose_bots!(@ana)
    @quick.answer!(table, @bo, false)
    assert_predicate table.reload, :asking?
    @quick.answer!(table, @cy, false)

    assert_predicate table.reload, :bidding?
    assert_equal [ @bo, @cy ], @quick.table_of(@cy).players.order(:id).map(&:user)
  end

  test "people moved to another table are not alerted about each other" do
    full = fill(@ana, @bo, @cy, @di)
    late = User.create!(name: "Late", email_address: "late@example.com")
    other = @quick.seat!(@ed)
    @quick.seat!(late)
    @quick.give_up_seat!(full, @ana)
    assert_predicate other.reload, :pending?

    assert_enqueued_jobs(4, only: PublicTableAlertJob) { @quick.give_up_seat!(full, @bo) }
    assert_equal 4, full.reload.players.count
  end

  test "a game nobody is playing has no seat to offer" do
    bot_game
    travel 5.minutes

    assert_not @quick.bot_seat_for?(@bo)
    assert_predicate @quick.seat!(@bo), :pending?
  end

  test "a game someone gave up is not offered to them again" do
    game = bot_game
    @quick.seat!(@bo)
    @quick.give_up_seat!(game, @bo)

    assert_not_equal game, @quick.seat!(@bo, avoiding: [ game.id ])
  end

  test "giving up a seat during the game leaves it to a bot" do
    game = bot_game
    @quick.seat!(@bo)
    game.reload.give_up_seat!(@ana)

    assert_not_includes game.reload.users, @ana
    assert_equal 3, game.users.bots.count
    assert_predicate game, :bidding?
  end

  test "the game ends when the last person gives up their seat" do
    game = bot_game
    game.give_up_seat!(@ana)

    assert_not Game.exists?(game.id)
  end

  test "friends' games never take strangers" do
    friends_game = games(:one)
    friends_game.update!(turn_limit: :quick)

    assert_equal 0, @quick.waiting_for(@ed)
    assert_not_equal friends_game, @quick.seat!(@ed)
    assert_raises(ArgumentError) { friends_game.sit_down!(@ed) }
    assert_raises(ArgumentError) { friends_game.propose_bots!(@ana) }
  end

  test "strangers' tables have no code, invites or rematch" do
    table = @quick.seat!(@ana)

    assert_nil Game.with_code(table.game_code)
    assert_raises(ArgumentError) { table.invite!(@bo, by: @ana) }
    table.update_columns(status: Game.statuses[:done])
    assert_raises(ArgumentError) { table.reload.rematch!(@ana) }
  end

  test "one stranger can't end the game for the others" do
    game = bot_game
    @quick.seat!(@bo)

    assert_raises(ArgumentError) { game.reload.vote_to_end!(@bo) }
  end

  test "people kept apart by a block never share a table" do
    table = @quick.seat!(@ana)
    @bo.silence!(@ana, blocked: true)

    assert_equal 0, @quick.waiting_for(@bo)
    other = @quick.seat!(@bo)
    assert_not_equal table, other
    @quick.tidy!
    assert_predicate other.reload, :pending?

    table.reload.propose_bots!(@ana)
    table.players.find_by(user: @ana).seen!
    assert_not @quick.bot_seat_for?(@bo)
    assert @quick.bot_seat_for?(@cy)
  end

  test "strangers talk with ready-made phrases only" do
    table = @quick.seat!(@ana)

    assert_predicate table.messages.new(user: @ana, phrase: "hello"), :valid?
    assert_not_predicate table.messages.new(user: @ana, body: "Call me"), :valid?
  end

  private

  def fill(*users)
    users.map { |user| @quick.seat!(user) }.last.reload
  end

  def bot_game
    game = @quick.seat!(@ana)
    game.propose_bots!(@ana)
    game.players.find_by(user: @ana).seen!
    game.reload
  end
end
