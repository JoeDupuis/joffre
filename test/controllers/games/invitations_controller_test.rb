require "test_helper"

module Games
  class InvitationsControllerTest < ActionDispatch::IntegrationTest
    include ActiveJob::TestHelper

    setup do
      @game = games(:one)
      @game.update!(password: "secret")
      @friend = users(:stranger_two)
      Friendship.create!(user: users(:one), friend: @friend, pending: false)
    end

    test "the owner seats a friend without the game password and alerts them" do
      sign_in_as(users(:one))

      assert_enqueued_with(job: GameInviteNotificationJob) do
        post game_invitations_url(@game), params: { invitation: { user_id: @friend.id } }
      end

      assert_redirected_to @game
      assert_equal "Your friend was added to the game.", flash[:notice]
      assert_includes @game.reload.users, @friend
    end

    test "a non-owner cannot add players" do
      sign_in_as(users(:two))

      post game_invitations_url(@game), params: { invitation: { user_id: @friend.id } }

      assert_response :not_found
      assert_not_includes @game.reload.users, @friend
    end

    test "cannot add someone who is not the owner's friend" do
      sign_in_as(users(:one))

      post game_invitations_url(@game), params: { invitation: { user_id: users(:stranger_one).id } }

      assert_redirected_to @game
      assert_equal "That friend could not be added.", flash[:alert]
      assert_not_includes @game.reload.users, users(:stranger_one)
    end

    test "cannot add a friend once the game has started" do
      sign_in_as(users(:one))
      game = games(:playing_game)

      post game_invitations_url(game), params: { invitation: { user_id: @friend.id } }

      assert_redirected_to game
      assert_not_nil flash[:alert]
      assert_not_includes game.reload.users, @friend
    end

    test "cannot add a friend to a full table" do
      sign_in_as(users(:one))
      Friendship.create!(user: users(:one), friend: users(:stranger_one), pending: false)
      @game.players.create!(user: users(:no_friends), password: "secret")
      @game.players.create!(user: users(:stranger_one), password: "secret")

      post game_invitations_url(@game), params: { invitation: { user_id: @friend.id } }

      assert_redirected_to @game
      assert_not_nil flash[:alert]
      assert_not_includes @game.reload.users, @friend
    end

    test "the owner sees the share link and friend picker in the lobby" do
      sign_in_as(users(:one))

      get game_url(@game)

      assert_select ".game-invite input.link[value=?]", join_game_url(@game.game_code)
      assert_select ".game-invite select[name='invitation[user_id]'] option", text: @friend.name
    end

    test "other players see the share link but not the friend picker" do
      sign_in_as(users(:two))

      get game_url(@game)

      assert_select ".game-invite input.link"
      assert_select ".game-invite select", count: 0
    end
  end
end
