require "test_helper"

class TurnClockTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  setup do
    @game = games(:bidding_game)
    @game.update!(turn_limit: :quick)
    @game.deal_cards!
    @game.start_turn!
    @first, @second, @third, @dealer = @game.bidding_order
  end

  test "a game without a limit has no clock and never plays for anyone" do
    @game.update!(turn_limit: :unlimited)

    assert_no_enqueued_jobs(only: TurnTimeoutJob) { @game.start_turn! }
    assert_nil @game.turn_ends_at
    travel(1.week) { assert_not @game.bot_turn? }
  end

  test "each turn gets the whole limit" do
    freeze_time do
      assert_enqueued_with(job: TurnTimeoutJob, args: [ @game ], at: 5.minutes.from_now) do
        @game.place_bid!(player: @first, amount: nil)
      end
      assert_equal 5.minutes.from_now, @game.reload.turn_ends_at
    end
  end

  test "the clock waits for moves still being shown" do
    freeze_time do
      3.times { Move.record!(@game, :bid, player: @first) }
      @game.start_turn!

      assert_in_delta 5.minutes.from_now + 1.7, @game.turn_ends_at, 0.01
    end
  end

  test "a new hand leaves time to read the result of the last one" do
    freeze_time do
      @game.round_scores.create!(number: 1, team: 1, score: 5, bidder: @first)
      Move.record!(@game, :deal)
      @game.start_turn!

      assert_in_delta 5.minutes.from_now + 30, @game.turn_ends_at, 0.01
    end
  end

  test "nothing happens before time runs out" do
    assert_no_difference(-> { @game.bids.count }) { Bot.take_turn(@game) }
    assert_no_enqueued_jobs(only: BotTurnJob) { TurnTimeoutJob.perform_now(@game) }
  end

  test "a bot plays the turn when time runs out and the player stays in the game" do
    miss_turn

    assert_equal 1, @game.bids.where(player: @first).count
    assert_equal 1, @first.reload.missed_turns
    assert_equal @second, @game.reload.turn_player
    assert_operator @game.turn_ends_at, :>, Time.current
    assert @game.moves.last.by_bot?
    assert_equal 0, @first.seen_move
  end

  test "a bot plays a card when time runs out" do
    @game.place_bid!(player: @first, amount: 12)
    miss_turn

    assert_equal 1, @game.cards.played.where(player: @first).count
  end

  test "a player whose card a bot played is alerted when they lead next" do
    @game.place_bid!(player: @first, amount: 12)
    @game.cards.destroy_all
    leaders = [ @first, @second, @third ].each_with_index.map { |player, rank| @game.cards.create!(player:, suite: :red, rank:) }
    winner = @game.cards.create!(player: @dealer, suite: :red, rank: 7)
    @game.cards.create!(player: @dealer, suite: :blue, rank: 7)
    leaders.each { |card| @game.play_card!(card) }
    travel 6.minutes

    assert_enqueued_with(job: TurnNotificationJob, args: [ @dealer ]) { @game.play_card!(winner, by_bot: true) }
    assert_equal @dealer, @game.reload.turn_player
  end

  test "a player who wins the trick is alerted to lead if they put the phone away" do
    winner = win_trick_as_dealer

    assert_equal @dealer, @game.reload.turn_player
    assert_enqueued_with(job: TurnNotificationJob, args: [ @dealer, @game.turn_key ], at: Player::PRESENCE_WINDOW.from_now)
    assert_enqueued_jobs 1, only: TurnNotificationJob
    assert_predicate winner.reload, :trick
  end

  test "the alert to lead stays silent once the player has led" do
    win_trick_as_dealer
    turn = @game.reload.turn_key
    PushSubscription.create!(user: @dealer.user, endpoint: "https://fcm.googleapis.com/fcm/send/dealer", p256dh_key: "key", auth_key: "auth")
    alert = -> { with_vapid_keys { capture_web_pushes { TurnNotificationJob.perform_now(@dealer, turn) } } }

    assert_not_empty alert.call
    @game.play_card!(@dealer.cards.in_hand.first)
    assert_empty alert.call
  end

  test "a reminder still knows its turn after waiting in the queue" do
    stored = ActiveJob::Arguments.deserialize(ActiveJob::Arguments.serialize([ @game.turn_ends_at ])).first

    assert_equal Game.find(@game.id).turn_ends_at, stored
  end

  test "a player who answers in time is not counted as late" do
    @first.update!(missed_turns: 1)
    @game.reload.place_bid!(player: @first, amount: nil)

    assert_equal 0, @first.reload.missed_turns
    assert_not @game.moves.last.by_bot?
  end

  test "a bot that is too late leaves the player's own move alone" do
    travel 6.minutes
    @game.place_bid!(player: @first, amount: 7)

    assert_raises(Game::TooLate) { @game.place_bid!(player: @first, amount: nil, by_bot: true) }
    assert_equal [ 7 ], @game.bids.reload.map(&:amount)
  end

  test "after two missed turns a bot plays right away until the player is back" do
    @first.update!(missed_turns: 1)
    @game.reload
    assert_enqueued_with(job: TurnNoticeJob, args: [ @first, :away ]) { miss_turn }
    assert_predicate @first.reload, :away?

    @second.update!(missed_turns: 2)
    @game.reload
    assert_enqueued_with(job: BotTurnJob, args: [ @game ]) { @game.start_turn! }
    assert_nil @game.turn_ends_at

    @game.welcome_back!(@second.user)
    assert_not @second.reload.away?
    assert_not @game.bot_turn?
    assert_operator @game.turn_ends_at, :>, Time.current
  end

  test "coming back does not restart someone else's clock" do
    @dealer.update!(missed_turns: 2)
    ends_at = @game.reload.turn_ends_at

    travel(30.seconds) { @game.welcome_back!(@dealer.user) }
    assert_equal ends_at, @game.reload.turn_ends_at
  end

  test "the game waits when everyone is away and goes on when someone is back" do
    @game.players.update_all(missed_turns: 2)
    @game.reload
    assert_no_enqueued_jobs(only: [ BotTurnJob, TurnTimeoutJob, TurnNotificationJob ]) { @game.start_turn! }
    assert_no_enqueued_jobs(only: BotTurnJob) { NudgeBotsJob.perform_now }

    assert_enqueued_with(job: BotTurnJob, args: [ @game ]) { @game.welcome_back!(@third.user) }
  end

  test "a restart in the middle of a turn gives a minute more" do
    travel 6.minutes do
      with_boot_at(Time.current.floor) do
        assert_no_enqueued_jobs(only: BotTurnJob) { TurnTimeoutJob.perform_now(@game) }
        assert_equal Time.current.floor + 1.minute, @game.reload.turn_ends_at
        travel 61.seconds
        assert_enqueued_with(job: BotTurnJob, args: [ @game ]) { NudgeBotsJob.perform_now }
      end
    end
  end

  test "a slow game reminds the player before time runs out" do
    freeze_time do
      @game.update!(turn_limit: :slow)
      assert_enqueued_with(job: TurnNoticeJob, args: [ @first, :reminder, 1.day.from_now ], at: 21.hours.from_now) { @game.start_turn! }
    end
  end

  test "a new player in the seat starts fresh" do
    @first.update!(missed_turns: 2)
    @game.reload.start_turn!
    friend = User.create!(name: "Friend", email_address: "friend@joffre.test", password: "password")
    Friendship.create!(user: @game.owner, friend:, pending: false)
    @game.replace_player!(@first, friend)

    assert_not @first.reload.away?
    assert_not_nil @game.reload.turn_ends_at
  end

  test "a table left alone finishes nothing on its own" do
    perform_enqueued_jobs(only: BotTurnJob) do
      40.times do
        break if @game.reload.everyone_away?

        travel_to @game.turn_ends_at + 1.second if @game.turn_ends_at
        TurnTimeoutJob.perform_now(@game)
      end
    end

    assert @game.everyone_away?
    assert_predicate @game, :in_progress?
  end

  private

  def win_trick_as_dealer
    freeze_time
    @game.place_bid!(player: @first, amount: 12)
    @game.cards.destroy_all
    leaders = [ @first, @second, @third ].each_with_index.map { |player, rank| @game.cards.create!(player:, suite: :red, rank:) }
    winner = @game.cards.create!(player: @dealer, suite: :red, rank: 7)
    [ @first, @second, @third, @dealer ].each_with_index { |player, rank| @game.cards.create!(player:, suite: :blue, rank:) }
    leaders.each { |card| @game.play_card!(card) }
    clear_enqueued_jobs
    @game.play_card!(winner)
    winner
  end

  def miss_turn
    travel 6.minutes
    Bot.take_turn(Game.find(@game.id))
    @game.reload
  end

  def with_boot_at(time)
    before = Rails.configuration.x.booted_at
    Rails.configuration.x.booted_at = time
    yield
  ensure
    Rails.configuration.x.booted_at = before
  end
end
