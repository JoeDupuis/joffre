require "test_helper"

class FriendshipsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:one)
    sign_in_as @user
  end

  test "should get index" do
    get friendships_url
    assert_response :success
  end

  test "friends, requests and past players show their photo or their initial" do
    users(:stranger_two).update!(photo_key: "friend-key")
    users(:stranger_one).update!(photo_key: "stranger-key")
    Friendship.create!(user: @user, friend: users(:stranger_two), pending: false)
    Friendship.create!(user: users(:stranger_one), friend: @user, pending: true)

    get friendships_url

    assert_select ".invitation-card .avatar img[src='#{player_photo_path("friend-key")}']", count: 1
    assert_select ".invitation-card .avatar img[src='#{player_photo_path("stranger-key")}']", count: 1
    assert_select "#played-with .person", text: /No Friends User/ do
      assert_select ".avatar", text: "N"
      assert_select ".avatar img", count: 0
    end
  end

  test "should get new" do
    get new_friendship_url
    assert_response :success
  end

  test "should create invitation with email" do
    assert_difference("Friendship.count") do
      post friendships_url, params: { friendship: { friend_identifier: "no_friends@example.com" } }
    end

    assert_redirected_to friendships_url
  end

  test "should create invitation with friend code" do
    assert_difference("Friendship.count") do
      post friendships_url, params: { friendship: { friend_identifier: "NOFRIEND" } }
    end

    assert_redirected_to friendships_url
  end

  test "should accept friend request" do
    no_friends = users(:no_friends)
    friendship = Friendship.create!(user: no_friends, friend: @user, pending: true)

    patch friendship_url(friendship)
    assert_redirected_to friendships_url

    friendship.reload
    assert_not friendship.pending

    reciprocal = Friendship.find_by(user: @user, friend: no_friends)
    assert reciprocal
    assert_not reciprocal.pending
  end

  test "should decline friend request" do
    no_friends = users(:no_friends)
    friendship = Friendship.create!(user: no_friends, friend: @user, pending: true)

    assert_difference("Friendship.count", -1) do
      delete friendship_url(friendship)
    end

    assert_redirected_to friendships_url
  end

  test "should cancel sent friend request" do
    no_friends = users(:no_friends)
    friendship = Friendship.create!(user: @user, friend: no_friends, pending: true)

    assert_difference("Friendship.count", -1) do
      delete friendship_url(friendship)
    end

    assert_redirected_to friendships_url
  end

  test "should not accept friend request from unrelated users" do
    stranger1 = users(:stranger_one)
    stranger2 = users(:stranger_two)

    friendship = Friendship.create!(user: stranger1, friend: stranger2, pending: true)

    patch friendship_url(friendship)

    assert_response :not_found

    friendship.reload
    assert friendship.pending
  end

  test "should not delete friend request from unrelated users" do
    stranger1 = users(:stranger_one)
    stranger2 = users(:stranger_two)

    friendship = Friendship.create!(user: stranger1, friend: stranger2, pending: true)

    delete friendship_url(friendship)

    assert_response :not_found

    assert Friendship.exists?(friendship.id)
  end

  test "should not accept own sent friend request" do
    no_friends = users(:no_friends)
    # User one sends request to no_friends
    friendship = Friendship.create!(user: @user, friend: no_friends, pending: true)

    # User one tries to accept their own sent request - should fail
    patch friendship_url(friendship)

    assert_response :not_found

    # Verify the friendship is still pending
    friendship.reload
    assert friendship.pending
  end

  test "people from past games who are not friends can be added" do
    get friendships_url
    assert_select "#played-with .name", text: "No Friends User"
    assert_select "#played-with .name", text: "User Two", count: 0

    post friendships_url, params: { friendship: { friend_id: users(:no_friends).id } }

    assert_redirected_to friendships_url
    assert_equal "Friend request sent to No Friends User", flash[:notice]
    get friendships_url
    assert_select "#played-with .name", text: "No Friends User", count: 0
  end

  test "bots and people from games that never started are not suggested" do
    Player.where(user: users(:no_friends)).where.not(game: games(:one)).destroy_all
    games(:one).players.create!(user: users(:no_friends))
    games(:bidding_game).players.find_by!(user: users(:stranger_one)).update!(user: Bot.free_for(games(:bidding_game)))

    names = @user.played_with.map(&:name)

    assert_equal [ "Stranger One" ], names
  end

  test "someone never played with cannot be added by id" do
    assert_no_difference("Friendship.count") do
      post friendships_url, params: { friendship: { friend_id: users(:stranger_two).id } }
    end

    assert_not_nil flash[:alert]
  end

  test "asking someone who already asked you makes you friends" do
    Friendship.create!(user: users(:no_friends), friend: @user, pending: true)

    post friendships_url, params: { friendship: { friend_identifier: "NOFRIEND" } }

    assert_equal "You are now friends with No Friends User", flash[:notice]
    assert_includes @user.reload.all_friends, users(:no_friends)
    assert_not Friendship.pending.exists?(user: users(:no_friends))
  end

  test "should redirect to login when not authenticated for index" do
    sign_out
    get friendships_url
    assert_redirected_to new_session_url
  end

  test "should redirect to login when not authenticated for new" do
    sign_out
    get new_friendship_url
    assert_redirected_to new_session_url
  end

  test "should redirect to login when not authenticated for create" do
    sign_out
    assert_no_difference("Friendship.count") do
      post friendships_url, params: { friendship: { friend_identifier: "no_friends@example.com" } }
    end
    assert_redirected_to new_session_url
  end

  test "should redirect to login when not authenticated for update" do
    sign_out
    patch friendship_url(friendships(:one))
    assert_redirected_to new_session_url
  end

  test "should redirect to login when not authenticated for destroy" do
    sign_out
    assert_no_difference("Friendship.count") do
      delete friendship_url(friendships(:one))
    end
    assert_redirected_to new_session_url
  end
end
