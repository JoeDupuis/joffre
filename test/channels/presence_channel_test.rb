require "test_helper"

class PresenceChannelTest < ActionCable::Channel::TestCase
  setup do
    @player = players(:playing_game_player_one)
  end

  test "records when a player is at the table" do
    stub_connection current_user: @player.user
    subscribe game_id: @player.game_id
    assert subscription.confirmed?
    assert_not_predicate @player.reload, :watching?

    perform :here
    assert_predicate @player.reload, :watching?
  end

  test "rejects someone who is not in the game" do
    stub_connection current_user: users(:stranger_two)
    subscribe game_id: @player.game_id

    assert subscription.rejected?
  end
end
