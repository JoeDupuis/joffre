require "test_helper"

class PublicTableAlertJobTest < ActiveJob::TestCase
  setup do
    @table = Matchmaking.new.seat!(users(:one))
    Matchmaking.new.seat!(users(:two))
    @table.reload.propose_bots!(users(:two))
    @player = @table.players.find_by(user: users(:one))
  end

  test "someone away from the page hears about arrivals and questions" do
    assert_match "User Two sat down at your table", push("arrival").first[:message]
    assert_match "User Two wants to start now with bots", push("proposal").first[:message]
    assert_no_match "Public Game", push("arrival").first[:message] + push("proposal").first[:message]
  end

  test "someone at the table is not alerted" do
    @player.seen!
    assert_empty push("arrival")
  end

  test "an answered question sends nothing" do
    @player.agreed!
    assert_empty push("proposal")
  end

  private

  def push(kind)
    with_vapid_keys do
      capture_web_pushes { PublicTableAlertJob.perform_now(@player, kind, users(:two)) }
    end
  end
end
