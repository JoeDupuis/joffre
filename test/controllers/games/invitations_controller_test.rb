require "test_helper"

module Games
  class InvitationsControllerTest < ActionDispatch::IntegrationTest
    include ActiveJob::TestHelper

    setup do
      @game = games(:one)
      @friend = users(:stranger_two)
      Friendship.create!(user: users(:one), friend: @friend, pending: false)
    end

    test "the list of friends to invite shows their photos" do
      @friend.update!(photo_key: "friend-key")
      sign_in_as(users(:one))

      get new_game_invitation_url(@game)

      assert_select ".person .avatar img[src='#{player_photo_path("friend-key")}']", count: 1
    end

    test "inviting a friend to a seat holds it without seating them" do
      sign_in_as(users(:one))

      assert_enqueued_with(job: InvitationNotificationJob) { invite(@friend, team: 2) }

      assert_redirected_to @game
      assert_equal "Stranger Two was invited.", flash[:notice]
      assert_not_includes @game.reload.users, @friend
      get game_url(@game)
      assert_select ".team:nth-child(2) .player.-invited .name", text: @friend.name
      assert_select ".vacancy", count: 1
    end

    test "inviting without a seat stays on the page while seats are free" do
      sign_in_as(users(:one))

      invite(@friend)
      assert_redirected_to new_game_invitation_url(@game)

      Friendship.create!(user: users(:one), friend: users(:stranger_one), pending: false)
      invite(users(:stranger_one))
      assert_redirected_to @game
    end

    test "any seated player can invite their own friends" do
      sign_in_as(users(:two))
      Friendship.create!(user: users(:two), friend: users(:stranger_one), pending: false)

      invite(users(:stranger_one))
      assert_equal users(:two), @game.invitations.sole.inviter

      assert_no_difference("Invitation.count") { invite(@friend) }
    end

    test "outsiders cannot invite" do
      sign_in_as(@friend)
      Friendship.create!(user: @friend, friend: users(:stranger_one), pending: false)

      invite(users(:stranger_one))

      assert_response :not_found
      get new_game_invitation_url(@game)
      assert_response :not_found
      assert_empty @game.invitations.reload
    end

    test "cannot invite strangers, seated friends or the same friend twice" do
      sign_in_as(users(:one))
      invite(@friend)

      [ users(:stranger_one), users(:two), @friend ].each do |user|
        assert_no_difference("Invitation.count") { invite(user) }
        assert_redirected_to @game
        assert_not_nil flash[:alert]
      end
    end

    test "cannot invite to a started game or when every seat is spoken for" do
      sign_in_as(users(:one))
      assert_no_difference("Invitation.count") { invite(@friend, game: games(:playing_game)) }

      @game.seat_bots!(4)
      assert_no_difference("Invitation.count") { invite(@friend) }
      assert_not_nil flash[:alert]
    end

    test "the invited friend sees the invite and joins" do
      invitation = @game.invite!(@friend, by: users(:one), team: 2)
      sign_in_as(@friend)

      [ root_url, games_url ].each do |page|
        get page
        assert_select "#game-invitations form[action=?]", game_invitation_path(@game, invitation), count: 2
      end
      get friendships_url
      assert_select ".masthead .count-badge", text: "1"

      patch game_invitation_url(@game, invitation)

      assert_redirected_to @game
      assert_equal 2, @game.players.find_by!(user: @friend).team
      assert_empty @game.invitations.reload
    end

    test "the invited friend declines and can be asked again" do
      invitation = @game.invite!(@friend, by: users(:one))
      sign_in_as(@friend)

      delete game_invitation_url(@game, invitation)

      assert_redirected_to root_url
      assert_predicate invitation.reload, :declined?
      get root_url
      assert_select "#game-invitations", count: 0

      sign_in_as(users(:one))
      get game_url(@game)
      assert_select ".reply", text: /Stranger Two declined/
      assert_select ".vacancy", count: 2
      get new_game_invitation_url(@game)
      assert_select "button", text: "Ask again"

      invite(@friend)
      assert_predicate invitation.reload, :pending?
    end

    test "a declined invite cannot be accepted later" do
      invitation = @game.invite!(@friend, by: users(:one))
      invitation.declined!
      sign_in_as(@friend)

      assert_no_difference("Player.count") { patch game_invitation_url(@game, invitation) }
      assert_redirected_to games_url
    end

    test "nobody else can use someone's invite" do
      invitation = @game.invite!(@friend, by: users(:one))
      sign_in_as(users(:stranger_one))

      assert_no_difference("Player.count") { patch game_invitation_url(@game, invitation) }
      delete game_invitation_url(@game, invitation)

      assert_response :not_found
      assert_predicate invitation.reload, :pending?
    end

    test "the inviter and the owner can cancel, other players cannot" do
      Friendship.create!(user: users(:two), friend: users(:stranger_one), pending: false)
      by_owner = @game.invite!(@friend, by: users(:one))
      by_two = @game.invite!(users(:stranger_one), by: users(:two))

      sign_in_as(users(:two))
      delete game_invitation_url(@game, by_owner)
      assert_response :not_found
      get game_url(@game)
      assert_select "button", text: "Cancel invite", count: 1

      sign_in_as(users(:one))
      delete game_invitation_url(@game, by_two)
      assert_redirected_to @game
      assert_not Invitation.exists?(by_two.id)
    end

    test "answering a cancelled invite says it is gone" do
      invitation = @game.invite!(@friend, by: users(:one))
      invitation.destroy!
      sign_in_as(@friend)

      patch game_invitation_url(@game, invitation)
      assert_redirected_to games_url
      assert_not_nil flash[:alert]

      delete game_invitation_url(@game, invitation)
      assert_redirected_to games_url
      assert_not_nil flash[:alert]
    end

    test "someone with the code can still take a seat held by an invite" do
      Friendship.create!(user: users(:one), friend: users(:stranger_one), pending: false)
      invited = @game.invite!(@friend, by: users(:one))
      @game.invite!(users(:stranger_one), by: users(:one))
      sign_in_as(users(:no_friends))

      post games_players_url, params: { player: { game_code: @game.game_code } }

      assert_redirected_to @game
      get game_url(@game)
      assert_select ".player.-invited", count: 1
      assert_select ".reply", text: /someone else took the seat/

      sign_in_as(users(:stranger_one))
      patch game_invitation_url(@game, @game.invitations.find_by!(user: users(:stranger_one)))
      assert_predicate @game.seating, :full?

      sign_in_as(@friend)
      get root_url
      assert_select "#game-invitations", count: 0
      patch game_invitation_url(@game, invited)
      assert_redirected_to games_url
      assert_not_nil flash[:alert]
    end

    test "joining with the code uses up the invite and its seat" do
      @game.invite!(@friend, by: users(:one), team: 2)
      sign_in_as(@friend)

      get join_game_url(@game.game_code)
      assert_select ".invitation-answer button", count: 2
      post games_players_url, params: { player: { game_code: @game.game_code } }

      assert_equal 2, @game.players.find_by!(user: @friend).team
      assert_empty @game.invitations.reload
    end

    test "bots leave held seats alone" do
      sign_in_as(users(:one))
      @game.invite!(@friend, by: users(:one), team: 1)

      post game_bots_url(@game), params: { fill: true }
      assert_equal 3, @game.players.count
      assert_equal 2, @game.players.last.team

      post game_bots_url(@game), params: { team: 1 }
      assert_equal 3, @game.players.count
      assert_not_nil flash[:alert]
    end

    test "a seat on a team with none left goes to nobody" do
      sign_in_as(users(:one))
      post game_bots_url(@game), params: { team: 1 }

      assert_no_difference("Player.count") { post game_bots_url(@game), params: { team: 1 } }
      assert_no_difference("Invitation.count") { invite(@friend, team: 1) }
      assert_not_nil flash[:alert]
    end

    test "invites leave with the player who sent them" do
      Friendship.create!(user: users(:two), friend: users(:stranger_one), pending: false)
      @game.invite!(users(:stranger_one), by: users(:two))
      kept = @game.invite!(@friend, by: users(:one))

      @game.players.find_by!(user: users(:two)).destroy!

      assert_equal [ kept ], @game.invitations.reload.to_a
    end

    test "starting the game closes its invites" do
      @game.invite!(@friend, by: users(:one)).declined!
      @game.seat_bots!(4)

      @game.reload.update!(status: :bidding)

      assert_empty Invitation.where(game: @game)
    end

    test "opening the game link with an invite leads to the answer page" do
      @game.invite!(@friend, by: users(:one))
      sign_in_as(@friend)

      get game_url(@game)

      assert_redirected_to join_game_url(@game.game_code)
    end

    test "a deleted game takes its invites with it" do
      @game.invite!(@friend, by: users(:one))

      assert_difference("Invitation.count", -1) { @game.destroy! }
    end

    test "unfriending withdraws invites between the two" do
      @game.invite!(@friend, by: users(:one))

      Friendship.find_by!(user: users(:one), friend: @friend).remove!

      assert_empty @game.invitations.reload
    end

    test "the lobby shows the share link and code to every player" do
      [ users(:one), users(:two) ].each do |user|
        sign_in_as(user)
        get game_url(@game)

        assert_select ".game-invite input.link[value=?]", join_game_url(@game.game_code)
        assert_select ".game-invite .code", text: @game.game_code
        assert_select ".vacancy a[href=?]", new_game_invitation_path(@game, team: 1)
      end
    end

    private

    def invite(user, team: nil, game: @game)
      post game_invitations_url(game), params: { invitation: { user_id: user.id, team: }.compact }
    end
  end
end
