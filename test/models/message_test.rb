require "test_helper"

class MessageTest < ActiveSupport::TestCase
  setup do
    @game = games(:playing_game)
    @author = players(:playing_game_player_one).user
  end

  test "is either written or a ready-made phrase" do
    assert @game.messages.build(user: @author, body: "Hello").valid?
    assert @game.messages.build(user: @author, phrase: "nice").valid?
    assert_not @game.messages.build(user: @author, body: "Hello", phrase: "nice").valid?
    assert_not @game.messages.build(user: @author, phrase: "rude").valid?
    assert_not @game.messages.build(user: @author, body: " \u200B ").valid?
    assert_not @game.messages.build(user: @author).valid?
  end

  test "has a length limit" do
    assert @game.messages.build(user: @author, body: "a" * 300).valid?
    assert_not @game.messages.build(user: @author, body: "a" * 301).valid?
  end

  test "remembers the hand only while a game is going" do
    assert_equal @game.current_round_number, @game.messages.create!(user: @author, body: "Hi").hand_number
    assert_nil games(:full_game).messages.create!(user: users(:one), body: "Hi").hand_number
  end

  test "is unread for everyone but its author until they read it" do
    message = @game.messages.create!(user: @author, body: "Hi")
    others = @game.players.includes(:user).reject { |player| player.user == @author }

    assert_empty Message.unread_by(@author)
    others.each { |player| assert_equal [ message ], Message.unread_by(player.user).to_a }

    others.first.read_messages!(message.id)
    assert_empty Message.unread_by(others.first.user)
    assert_equal [ message ], Message.unread_by(others.second.user).to_a
  end

  test "reading never goes backwards or past the last message" do
    first = @game.messages.create!(user: @author, body: "Hi")
    last = @game.messages.create!(user: @author, body: "Hi again")
    reader = @game.players.where.not(user: @author).first

    reader.read_messages!(last.id + 1000)
    assert_equal last.id, reader.reload.read_message
    reader.read_messages!(first.id)
    assert_equal last.id, reader.reload.read_message
  end

  test "someone who takes over a seat has nothing to catch up on" do
    @game.messages.create!(user: @author, body: "Hi")
    seat = @game.players.where.not(user: @author).first
    bot = Bot.free_for(@game)

    @game.replace_player!(seat, bot)

    assert_empty Message.unread_by(bot)
  end

  test "goes away with its game" do
    @game.messages.create!(user: @author, body: "Hi")

    assert_difference("Message.count", -1) { @game.destroy! }
  end
end
