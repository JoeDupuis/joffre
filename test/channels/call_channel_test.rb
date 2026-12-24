require "test_helper"

class CallChannelTest < ActionCable::Channel::TestCase
  setup do
    @player = players(:playing_game_player_one)
    @stream = "call:#{@player.game_id}"
  end

  test "passes a player's signals to the whole table" do
    join @player.user

    perform :signal, kind: "here", muted: true, name: "Somebody else", player: 0, user: 0

    message = broadcasts(@stream).map { |json| JSON.parse(json) }.sole
    assert_equal({ "from" => "#{@player.user_id}.tab-1", "kind" => "here", "muted" => true, "player" => @player.id, "user" => @player.user_id, "name" => @player.user.name }, message)
  end

  test "ignores unknown and oversized signals" do
    join @player.user

    perform :signal, kind: "whisper"
    perform :signal, kind: "offer", description: "a" * 40.kilobytes

    assert_no_broadcasts @stream
  end

  test "says so when a player in the call disconnects" do
    join @player.user
    perform :signal, kind: "here"
    unsubscribe

    assert_equal "away", JSON.parse(broadcasts(@stream).last)["kind"]
  end

  test "connection details reach only the player they are for" do
    join @player.user

    perform :signal, kind: "candidate", to: "42.tab-2", candidate: "1.2.3.4"

    assert_no_broadcasts @stream
    assert_broadcasts "#{@stream}:42.tab-2", 1
    assert_has_stream "#{@stream}:#{@player.user_id}.tab-1"
  end

  test "someone whose seat is given away is taken out of the call" do
    seat = @player.game.players.where(owner: false).first
    former = seat.user_id

    @player.game.replace_player!(seat, Bot.free_for(@player.game))

    assert_includes broadcasts(@stream).map { |json| JSON.parse(json) }, { "kind" => "removed", "user" => former }
  end

  test "rejects someone who is not in the game" do
    join users(:stranger_two)

    assert subscription.rejected?
  end

  test "stops passing signals from someone who lost their seat" do
    join @player.user
    @player.update_columns(user_id: users(:stranger_two).id)

    perform :signal, kind: "here"

    assert_no_broadcasts @stream
  end

  private

  def join(user)
    stub_connection current_user: user
    subscribe game_id: @player.game_id, tab: "tab-1"
  end
end
