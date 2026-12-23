require "test_helper"

class PresenceChannelTest < ActionCable::Channel::TestCase
  setup do
    @player = players(:playing_game_player_one)
  end

  test "records when a player is at the table and when they leave" do
    stub_connection current_user: @player.user
    subscribe game_id: @player.game_id
    assert subscription.confirmed?

    perform :here
    assert_predicate @player.reload, :watching?

    perform :away
    assert_not_predicate @player.reload, :watching?

    perform :here
    unsubscribe
    assert_not_predicate @player.reload, :watching?
  end

  test "rejects someone who is not in the game" do
    stub_connection current_user: users(:stranger_two)
    subscribe game_id: @player.game_id

    assert subscription.rejected?
  end
end
