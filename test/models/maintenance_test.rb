require "test_helper"

class MaintenanceTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  setup do
    @directory = Dir.mktmpdir
    Maintenance.file = Pathname(@directory).join("maintenance")
    @game = games(:bidding_game)
    @game.update!(turn_limit: :quick)
    @game.deal_cards!
    @game.start_turn!
    freeze_time
  end

  teardown do
    Maintenance.file = nil
    FileUtils.remove_entry(@directory)
  end

  test "a player keeps the time they had left" do
    @game.update_columns(turn_ends_at: 3.minutes.from_now)
    Maintenance.start!
    travel 2.hours

    assert_enqueued_with(job: TurnTimeoutJob, args: [ @game ], at: 3.minutes.from_now) { Maintenance.finish! }
    assert_equal 3.minutes.from_now, @game.reload.turn_ends_at
    assert_not Maintenance.on?
  end

  test "a one-day turn still gets its reminder" do
    @game.update!(turn_limit: :slow)
    @game.update_columns(turn_ends_at: 5.hours.from_now)
    Maintenance.start!
    travel 1.day
    Maintenance.finish!

    assert_enqueued_with(job: TurnNoticeJob, args: [ @game.turn_player, :reminder, 5.hours.from_now ], at: 2.hours.from_now)
  end

  test "a reminder that already went out is not sent again" do
    @game.update!(turn_limit: :slow)
    @game.update_columns(turn_ends_at: 1.hour.from_now)
    Maintenance.start!
    travel 1.day

    assert_no_enqueued_jobs(only: TurnNoticeJob) { Maintenance.finish! }
  end

  test "starting twice keeps the first time" do
    @game.update_columns(turn_ends_at: 3.minutes.from_now)
    Maintenance.start!
    travel 1.hour
    Maintenance.start!
    travel 1.hour
    Maintenance.finish!

    assert_equal 3.minutes.from_now, @game.reload.turn_ends_at
  end

  test "games without a clock and finished games are left alone" do
    @game.update_columns(turn_ends_at: nil)
    games(:playing_game).update_columns(status: :done, turn_ends_at: 1.minute.ago)
    Maintenance.start!
    travel 1.hour

    assert_no_enqueued_jobs { Maintenance.finish! }
    assert_nil @game.reload.turn_ends_at
  end

  test "no bot takes over a turn that runs out while the app is being stopped" do
    @game.update_columns(turn_ends_at: 10.seconds.from_now)
    Maintenance.start!
    travel 1.minute

    assert_not @game.bot_turn?
    Maintenance.finish!
    assert_equal 10.seconds.from_now, @game.reload.turn_ends_at
  end

  test "a damaged marker does not keep the app from starting" do
    Maintenance.file.write("")

    assert_equal 0, Maintenance.finish!
    assert_not Maintenance.on?
  end

  test "nothing happens without maintenance" do
    assert_nil Maintenance.finish!
  end
end
