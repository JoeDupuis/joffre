require "test_helper"

class EndAbandonedGamesJobTest < ActiveJob::TestCase
  setup do
    @game = games(:playing_game)
    @game.players.update_all(last_seen_at: Time.current)
  end

  test "ends a game when everyone still around has voted" do
    players(:playing_game_player_one).update!(voted_to_end: true)
    players(:playing_game_player_two).update!(voted_to_end: true)
    @game.players.where(voted_to_end: false).update_all(last_seen_at: 8.days.ago)

    EndAbandonedGamesJob.perform_now

    assert_predicate @game.reload, :ended?
  end

  test "leaves other games alone" do
    @game.players.update_all(last_seen_at: 8.days.ago)

    EndAbandonedGamesJob.perform_now

    assert_predicate @game.reload, :playing?
  end
end
