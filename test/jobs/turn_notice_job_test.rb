require "test_helper"

class TurnNoticeJobTest < ActiveJob::TestCase
  setup do
    @game = games(:bidding_game)
    @game.update!(turn_limit: :slow)
    @game.start_turn!
    @player = @game.turn_player
    PushSubscription.create!(user: @player.user, endpoint: "https://fcm.googleapis.com/fcm/send/late", p256dh_key: "key", auth_key: "auth")
  end

  test "reminds the player whose turn is about to end" do
    assert_equal "The others are waiting for you! You still have about 3 hours, then a bot will play this turn for you.", body_of(:reminder, @game.turn_ends_at)
  end

  test "stays silent once the turn was played" do
    turn = @game.turn_ends_at
    @game.place_bid!(player: @player, amount: nil)

    assert_nil body_of(:reminder, turn)
  end

  test "stays silent while the player has the table open" do
    @player.seen!

    assert_nil body_of(:reminder, @game.turn_ends_at)
  end

  test "tells an away player that a bot took over" do
    assert_nil body_of(:away)
    @player.update!(missed_turns: 2)

    assert_match "I'm back", body_of(:away)
  end

  test "stays silent when someone else took the seat and has a new clock" do
    before = @game.turn_ends_at
    @game.update_columns(turn_ends_at: before + 1.hour)

    assert_nil body_of(:reminder, before)
  end

  test "says the game is waiting when everyone is away" do
    @game.players.update_all(missed_turns: 2)
    @player.reload

    assert_match "Everyone is away", body_of(:away)
  end

  test "the first turn alert keeps the time for later, unless it is short" do
    assert_equal "Time to make your bid.", turn_body
    @game.update!(turn_limit: :quick)
    assert_equal "Time to make your bid. If you’re not around, a bot will play this turn for you after 5 minutes.", turn_body
  end

  private

  def turn_body
    pushes = with_vapid_keys { capture_web_pushes { TurnNotificationJob.perform_now(@player.reload) } }
    JSON.parse(pushes.first[:message]).dig("options", "body")
  end

  def body_of(*args)
    pushes = with_vapid_keys { capture_web_pushes { TurnNoticeJob.perform_now(@player, *args) } }
    JSON.parse(pushes.first[:message]).dig("options", "body") if pushes.any?
  end
end
