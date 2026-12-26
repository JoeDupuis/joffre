require "test_helper"

class StandInVoteTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  setup do
    @game = games(:bidding_game)
    @game.deal_cards!
    @game.start_turn!
    @host, @second, @third, @fourth = @game.bidding_order
    @game.players.owner.each { |player| player.update!(owner: false) }
    @host.update!(owner: true)
    @game.reload
  end

  test "the table goes on without its host once most of the others agree" do
    travel 6.minutes
    vote(@second)
    assert_not @host.reload.away?

    assert_enqueued_with(job: TurnNoticeJob, args: [ @host, :away ]) do
      assert_enqueued_with(job: BotTurnJob, args: [ @game ]) { vote(@third) }
    end
    assert_predicate @host.reload, :away?
    assert_predicate @host, :owner?
    assert_equal 0, @game.stand_in_votes

    Bot.take_turn(Game.find(@game.id))
    assert_equal @second, Game.find(@game.id).turn_player
    assert @game.moves.last.by_bot?
  end

  test "the host takes their seat back" do
    travel 6.minutes
    vote(@second)
    vote(@third)

    @game.reload.welcome_back!(@host.user)

    assert_not @host.reload.away?
    assert_not @game.reload.bot_turn?
    assert_equal @host, @game.turn_player
    assert_raises(ArgumentError) { vote(@second) }
  end

  test "one vote is enough when only one other person is left" do
    [ @third, @fourth ].each { |player| @game.replace_player!(player, Bot.free_for(@game)) }
    travel 6.minutes
    vote(@second)

    assert_predicate @host.reload, :away?
  end

  test "people gone for a week do not count, even when they leave after the vote" do
    travel 6.minutes
    vote(@second)
    User.where(id: [ @third, @fourth ].map(&:user_id)).update_all(last_active_at: 8.days.ago)
    EndAbandonedGamesJob.perform_now

    assert_predicate @host.reload, :away?
    assert_predicate @game.reload, :in_progress?
  end

  test "a player gets five minutes before anyone can vote" do
    travel 4.minutes
    assert_raises(ArgumentError) { vote(@second) }
    travel 2.minutes
    vote(@second)
    assert_equal 1, @game.stand_in_votes
  end

  test "votes are gone once the player plays" do
    travel 6.minutes
    vote(@second)
    @game.reload.place_bid!(player: @host, amount: nil)

    assert_equal 0, @game.stand_in_votes
  end

  test "votes count again when a seat goes to a bot" do
    travel 6.minutes
    vote(@second)
    [ @third, @fourth ].each { |player| Game.find(@game.id).replace_player!(player, Bot.free_for(@game)) }

    assert_predicate @host.reload, :away?
  end

  test "a bot that lost its turn is nudged" do
    travel 6.minutes
    vote(@second)
    vote(@third)

    assert_enqueued_with(job: BotTurnJob, args: [ @game ]) { NudgeBotsJob.perform_now }
  end

  test "voting again and again alerts the others once" do
    travel 6.minutes
    assert_enqueued_jobs(2, only: StandInVoteAlertJob) do
      3.times do
        vote(@second)
        Game.find(@game.id).withdraw_stand_in_vote!(@second.user)
      end
    end
  end

  test "a vote can be taken back" do
    travel 6.minutes
    vote(@second)
    @game.withdraw_stand_in_vote!(@second.user)
    vote(@third)

    assert_not @host.reload.away?
  end

  test "only for the player everyone waits for, by someone else who is there" do
    travel 6.minutes
    assert_raises(ArgumentError) { vote(@second, for_player: @third) }
    assert_raises(ArgumentError) { vote(@host) }
    @second.update!(missed_turns: 2)
    assert_raises(ArgumentError) { vote(@second) }
    assert_raises(ArgumentError) { @game.vote_for_stand_in!(users(:stranger_two), @host.id) }
  end

  test "a game with a time limit has no such vote" do
    @game.update!(turn_limit: :slow)
    travel 6.minutes

    assert_raises(ArgumentError) { vote(@second) }
  end

  test "without a time limit, a table where everyone is away waits" do
    @game.players.update_all(missed_turns: 2)

    assert_not Game.find(@game.id).bot_turn?
  end

  test "the first vote alerts the others who are not at the table" do
    travel 6.minutes
    PushSubscription.create!(user: @third.user, endpoint: "https://fcm.googleapis.com/fcm/send/vote", p256dh_key: "key", auth_key: "auth")
    assert_enqueued_jobs(2, only: StandInVoteAlertJob) { vote(@second) }

    body = JSON.parse(alert.first[:message]).dig("options", "body")
    assert_equal "#{@second.user.name} wants a bot to play for #{@host.user.name}. Open the game to vote.", body

    @third.seen!
    assert_empty alert
    @third.update!(last_seen_at: nil)
    @game.reload.place_bid!(player: @host, amount: nil)
    assert_empty alert
  end

  private

  def vote(player, for_player: @host)
    Game.find(@game.id).vote_for_stand_in!(player.user, for_player.id)
  end

  def alert
    with_vapid_keys { capture_web_pushes { StandInVoteAlertJob.perform_now(*[ @third, @second, @host ].map { |player| Player.find(player.id) }) } }
  end
end
