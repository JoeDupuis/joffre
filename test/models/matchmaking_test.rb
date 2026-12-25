require "test_helper"

class MatchmakingTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  setup do
    @matchmaking = Matchmaking.new
    @ana, @bo, @cy, @di, @ed = users(:one, :two, :no_friends, :stranger_one, :stranger_two)
  end

  test "the first person opens a table and the next ones sit there" do
    table = @matchmaking.seat!(@ana)

    assert_predicate table, :public?
    assert_predicate table, :relaxed?
    assert_equal table, @matchmaking.seat!(@bo)
    assert_equal table, @matchmaking.seat!(@bo)
    assert_equal 2, @matchmaking.waiting_for(@ed)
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
    @matchmaking.give_up_seat!(table, @bo)

    assert_nil table.reload.starts_at
    travel(1.minute) { table.start_if_due! }
    assert_predicate table.reload, :pending?
    assert_equal table, @matchmaking.seat!(@ed)
    assert_not_nil table.reload.starts_at
  end

  test "alone, starting with bots starts at once" do
    table = @matchmaking.seat!(@ana)
    table.propose_bots!(@ana)

    assert_predicate table.reload, :bidding?
    assert_equal 3, table.users.bots.count
  end

  test "the game starts as soon as everyone says yes" do
    table = fill(@ana, @bo, @cy)
    table.propose_bots!(@ana)
    @matchmaking.answer!(table, @bo, true)
    assert_predicate table.reload, :pending?
    @matchmaking.answer!(table, @cy, true)

    assert_predicate table.reload, :bidding?
    assert_equal 1, table.users.bots.count
    assert table.players.none?(&:away?)
  end

  test "someone who would rather wait keeps waiting at another table" do
    table = fill(@ana, @bo)
    table.propose_bots!(@ana)
    @matchmaking.answer!(table, @bo, false)

    assert_predicate table.reload, :bidding?
    assert_equal 3, table.users.bots.count
    assert_not_includes table.users, @bo
    assert_equal [ @bo ], @matchmaking.table_of(@bo).users.to_a
    assert_equal 1, @matchmaking.waiting_for(@ed)
  end

  test "with no answer at a live table a bot plays for the silent one" do
    table = fill(@ana, @bo)
    table.propose_bots!(@ana)
    travel(31.seconds) { table.start_if_due! }

    assert_predicate table.reload, :bidding?
    assert_predicate table.players.find_by(user: @bo), :away?
    assert_not_predicate table.players.find_by(user: @ana), :away?
  end

  test "a fourth person ends the question and starts the countdown" do
    table = fill(@ana, @bo, @cy)
    table.propose_bots!(@ana)
    @matchmaking.seat!(@di)

    assert_not_predicate table.reload, :asking?
    assert_in_delta 10.seconds.from_now, table.starts_at, 2
  end

  test "someone new gets time to answer too" do
    table = fill(@ana, @bo)
    table.propose_bots!(@ana)
    travel 25.seconds
    @matchmaking.seat!(@cy)

    travel 10.seconds
    table.start_if_due!
    assert_predicate table.reload, :pending?
  end

  test "the question goes away with the one who asked" do
    table = fill(@ana, @bo, @cy)
    table.propose_bots!(@ana)
    @matchmaking.answer!(table, @bo, true)
    @matchmaking.give_up_seat!(table, @ana)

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
    table = @matchmaking.seat!(@ana)
    @matchmaking.give_up_seat!(table, @ana)

    assert_not Game.exists?(table.id)
  end

  test "a live seat is freed when its page has been closed for a while" do
    table = fill(@di, @cy)
    travel 4.minutes
    table.players.find_by(user: @cy).still_waiting!

    assert_equal 1, @matchmaking.waiting_for(@ed)
    @matchmaking.tidy!
    assert_equal [ @cy ], table.reload.users.to_a
  end

  test "someone with alerts keeps their live seat longer but is not counted" do
    table = @matchmaking.seat!(@ana)
    travel 10.minutes

    assert_equal 0, @matchmaking.waiting_for(@ed)
    assert_equal table, @matchmaking.seat!(@di)
    travel 25.minutes
    @matchmaking.tidy!
    assert_not Game.exists?(table.id)
  end

  test "half empty tables come together" do
    full = fill(@ana, @bo, @cy, @di)
    other = @matchmaking.seat!(@ed)
    assert_not_equal full, other
    @matchmaking.give_up_seat!(full, @ana)

    assert_predicate other.reload, :ended?
    assert_equal full, @matchmaking.table_of(@ed)
    assert_equal full, @ed.public_game
    assert_not_nil full.reload.starts_at

    travel 2.hours
    @matchmaking.tidy!
    assert_not Game.exists?(other.id)
  end

  test "a new person takes a bot's seat when nobody is waiting" do
    game = bot_game
    assert @matchmaking.bot_seat_for?(@bo)

    assert_equal game, @matchmaking.seat!(@bo)
    assert_equal 2, game.reload.users.bots.count
    assert_equal 8, game.players.find_by(user: @bo).cards.count
  end

  test "waiting people come before bots' seats" do
    game = bot_game
    table = Game.create!(public: true, turn_limit: :relaxed)
    table.sit_down!(@bo)

    assert_equal table, @matchmaking.seat!(@cy)
    assert_equal 3, game.users.bots.count
  end

  test "a bot's seat in a live game comes before a table nobody is looking at" do
    abandoned = @matchmaking.seat!(@bo)
    travel 10.minutes
    game = Game.create!(public: true, turn_limit: :relaxed)
    game.sit_down!(@ana)
    game.propose_bots!(@ana)
    game.players.find_by(user: @ana).seen!

    assert_equal 0, @matchmaking.waiting_for(@di)
    assert_equal game, @matchmaking.seat!(@di)
    assert_equal [ @bo ], abandoned.reload.users.to_a
  end

  test "a game its last person stopped playing takes nobody new" do
    game = bot_game
    assert @matchmaking.bot_seat_for?(@bo)
    game.players.find_by(user: @ana).update!(missed_turns: Player::AWAY_AFTER)

    assert_not @matchmaking.bot_seat_for?(@bo)
  end

  test "two people who would rather wait keep waiting together" do
    table = fill(@ana, @bo, @cy)
    table.propose_bots!(@ana)
    @matchmaking.answer!(table, @bo, false)
    assert_predicate table.reload, :asking?
    @matchmaking.answer!(table, @cy, false)

    assert_predicate table.reload, :bidding?
    assert_equal [ @bo, @cy ], @matchmaking.table_of(@cy).players.order(:id).map(&:user)
  end

  test "people moved to another table are not alerted about each other" do
    full = fill(@ana, @bo, @cy, @di)
    late = User.create!(name: "Late", email_address: "late@example.com")
    other = @matchmaking.seat!(@ed)
    @matchmaking.seat!(late)
    @matchmaking.give_up_seat!(full, @ana)
    assert_predicate other.reload, :pending?

    assert_enqueued_jobs(4, only: PublicTableAlertJob) { @matchmaking.give_up_seat!(full, @bo) }
    assert_equal 4, full.reload.players.count
  end

  test "a game nobody is playing has no seat to offer" do
    bot_game
    travel 5.minutes

    assert_not @matchmaking.bot_seat_for?(@bo)
    assert_predicate @matchmaking.seat!(@bo), :pending?
  end

  test "a game someone gave up is not offered to them again" do
    game = bot_game
    @matchmaking.seat!(@bo)
    @matchmaking.give_up_seat!(game, @bo)

    assert_not_equal game, @matchmaking.seat!(@bo, avoiding: [ game.id ])
  end

  test "giving up a seat during the game leaves it to a bot" do
    game = bot_game
    @matchmaking.seat!(@bo)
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

  test "a public game from when there were two kinds plays on but takes nobody new" do
    game = bot_game
    game.update!(turn_limit: :slow)

    assert_not @matchmaking.bot_seat_for?(@bo)
    assert_equal 1.day, game.turn_time
    @matchmaking.give_up_seat!(game, @ana)
    assert_not Game.exists?(game.id)
  end

  test "friends' games never take strangers" do
    friends_game = games(:one)
    friends_game.update!(turn_limit: :quick)

    assert_equal 0, @matchmaking.waiting_for(@ed)
    assert_not_equal friends_game, @matchmaking.seat!(@ed)
    assert_raises(ArgumentError) { friends_game.sit_down!(@ed) }
    assert_raises(ArgumentError) { friends_game.propose_bots!(@ana) }
  end

  test "strangers' tables have no code, invites or rematch" do
    table = @matchmaking.seat!(@ana)

    assert_nil Game.with_code(table.game_code)
    assert_raises(ArgumentError) { table.invite!(@bo, by: @ana) }
    table.update_columns(status: Game.statuses[:done])
    assert_raises(ArgumentError) { table.reload.rematch!(@ana) }
  end

  test "one stranger can't end the game for the others" do
    game = bot_game
    @matchmaking.seat!(@bo)

    assert_raises(ArgumentError) { game.reload.vote_to_end!(@bo) }
  end

  test "people kept apart by a block never share a table" do
    table = @matchmaking.seat!(@ana)
    @bo.silence!(@ana, blocked: true)

    assert_equal 0, @matchmaking.waiting_for(@bo)
    other = @matchmaking.seat!(@bo)
    assert_not_equal table, other
    @matchmaking.tidy!
    assert_predicate other.reload, :pending?

    table.reload.propose_bots!(@ana)
    table.players.find_by(user: @ana).seen!
    assert_not @matchmaking.bot_seat_for?(@bo)
    assert @matchmaking.bot_seat_for?(@cy)
  end

  test "strangers talk with ready-made phrases only" do
    table = @matchmaking.seat!(@ana)

    assert_predicate table.messages.new(user: @ana, phrase: "hello"), :valid?
    assert_not_predicate table.messages.new(user: @ana, body: "Call me"), :valid?
  end

  private

  def fill(*users)
    users.map { |user| @matchmaking.seat!(user) }.last.reload
  end

  def bot_game
    game = @matchmaking.seat!(@ana)
    game.propose_bots!(@ana)
    game.players.find_by(user: @ana).seen!
    game.reload
  end
end
