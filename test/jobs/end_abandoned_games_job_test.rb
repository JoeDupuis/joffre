require "test_helper"

class EndAbandonedGamesJobTest < ActiveJob::TestCase
  setup do
    @game = games(:playing_game)
  end

  test "ends a game when everyone still around has voted" do
    players(:playing_game_player_one).update!(voted_to_end: true)
    players(:playing_game_player_two).update!(voted_to_end: true)
    User.where(id: @game.players.where(voted_to_end: false).select(:user_id)).update_all(last_active_at: 8.days.ago)

    EndAbandonedGamesJob.perform_now

    assert_predicate @game.reload, :ended?
  end

  test "leaves other games alone" do
    User.update_all(last_active_at: 8.days.ago)

    EndAbandonedGamesJob.perform_now

    assert_predicate @game.reload, :playing?
  end
end
