require "test_helper"

class OnlineChannelTest < ActionCable::Channel::TestCase
  setup do
    @user = users(:one)
    @friend = users(:two)
    stub_connection current_user: @user
    subscribe
  end

  test "someone with Joffre open is online for a little while" do
    assert_not_predicate @user.reload, :online?

    perform :here
    assert_predicate @user.reload, :online?

    travel 2.minutes
    assert_not_predicate @user, :online?
  end

  test "only friends are told who is online" do
    [ @friend, users(:stranger_one) ].each(&:here!)

    perform :friends
    assert_equal [], transmissions.last["online"]

    friendships(:one).accept!
    perform :friends
    assert_equal [ @friend.id ], transmissions.last["online"]
  end
end
