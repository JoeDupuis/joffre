require "test_helper"

class SilenceTest < ActiveSupport::TestCase
  include ActionCable::TestHelper

  setup do
    @game = games(:playing_game)
    @you, @other, @third = @game.ordered_players.map(&:user)
  end

  test "muting keeps friends, blocking ends friendships, requests and invitations" do
    you, friend = users(:one), users(:two)
    friendships(:one).accept!
    you.silence!(friend)
    assert_includes you.reload.all_friends, friend

    you.silence!(friend, blocked: true)
    assert_equal 1, you.silences.count
    assert you.blocks?(friend)
    assert_empty you.reload.all_friends
    assert_empty friend.reload.all_friends
  end

  test "muting someone already blocked keeps the block" do
    @you.silence!(@other, blocked: true)
    @you.silence!(@other)
    assert @you.blocks?(@other)
  end

  test "nobody silences themselves" do
    assert_raises(ActiveRecord::RecordInvalid) { @you.silence!(@you) }
  end

  test "a silenced player's messages don't count as unread" do
    @game.messages.create!(user: @other, body: "Hi")
    @you.silence!(@other)

    assert_empty Message.unread_by(@you)
    assert_equal 1, Message.unread_by(@third).count
  end

  test "a request from someone blocked stays out of sight" do
    you, stranger = users(:no_friends), users(:stranger_one)
    you.silence!(stranger, blocked: true)
    assert stranger.invite(you).persisted?

    assert_empty you.received_friend_requests
    assert_raises(ArgumentError) { you.invite(stranger) }
  end

  test "finds games without a block either way" do
    outsider = users(:no_friends)
    assert_includes Game.without_blocks_for(outsider), @game

    outsider.silence!(@you)
    assert_includes Game.without_blocks_for(outsider), @game
    assert_not @game.kept_apart_from?(outsider)

    outsider.silence!(@you, blocked: true)
    assert_not_includes Game.without_blocks_for(outsider), @game
    assert @game.kept_apart_from?(outsider)

    outsider.silences.destroy_all
    @you.silence!(outsider, blocked: true)
    assert_not_includes Game.without_blocks_for(outsider), @game
    assert @game.kept_apart_from?(outsider)
  end

  test "someone blocked can't join, but the one who blocked can" do
    host, guest = users(:one), users(:stranger_one)
    game = Game.create!(name: "Friday")
    game.players.create!(user: host, owner: true)

    guest.silence!(host, blocked: true)
    assert game.players.build(user: guest).valid?

    guest.silences.destroy_all
    host.silence!(guest, blocked: true)
    assert_not game.players.build(user: guest).valid?
  end

  test "a rematch leaves out the player its host blocked" do
    @game.update_columns(status: Game.statuses[:done])
    @you.silence!(@other, blocked: true)

    rematch = @game.rematch!(@you)

    assert_equal 3, rematch.players.count
    assert_not_includes rematch.users, @other
    assert_equal @you, rematch.owner
  end

  test "a rematch hosted by someone you blocked refuses you" do
    @game.update_columns(status: Game.statuses[:done])
    @you.silence!(@other, blocked: true)
    @game.rematch!(@other)

    assert_raises(ArgumentError) { @game.rematch!(@you) }
  end

  test "a friend blocked by the player who leaves can take that seat only" do
    friend = User.create!(name: "Friend", email_address: "friend@example.com", password: "password")
    owner = @game.owner
    leaving, staying = @game.players.where.not(user: owner).first(2)
    Friendship.create!(user: owner, friend:, pending: false)
    leaving.user.silence!(friend, blocked: true)

    assert_includes @game.replacement_candidates(leaving), friend
    assert_not_includes @game.replacement_candidates(staying), friend
  end

  test "blocking takes back an invitation to your table" do
    host, inviter, guest = 3.times.map { |n| User.create!(name: "Person #{n}", email_address: "p#{n}@example.com", password: "password") }
    game = Game.create!(name: "Friday")
    game.players.create!(user: host, owner: true)
    game.players.create!(user: inviter)
    game.invitations.create!(user: guest, inviter:, team: 1)

    host.silence!(guest, blocked: true)

    assert_empty game.invitations.reload
  end

  test "tells your own calls right away and nobody else" do
    message = capture_broadcasts(CallChannel.own_stream_name(@game.id, @you)) { @you.silence!(@other) }.sole
    assert_equal [ @other.id ], message["users"]
    assert_no_broadcasts(CallChannel.stream_name(@game.id)) { @you.silences.destroy_all }
  end

  test "disappears with either account" do
    person = User.create!(name: "Gone", email_address: "gone@example.com", password: "password")
    @you.silence!(person)
    person.silence!(@other)

    assert_difference("Silence.count", -2) { person.destroy! }
  end
end
