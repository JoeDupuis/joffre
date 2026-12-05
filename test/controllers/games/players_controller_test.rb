require "test_helper"

module Games
  class PlayersControllerTest < ActionDispatch::IntegrationTest
    def setup
      @user = users(:one)
      @other_user = users(:stranger_two)
      @game = games(:one)
      @game.update!(game_code: "ABC123")
    end

    test "should redirect to login when not authenticated for new" do
      get new_games_player_url
      assert_redirected_to new_session_path
    end

    test "should redirect to login when not authenticated for create" do
      post games_players_url, params: { player: { game_code: "ABC123" } }
      assert_redirected_to new_session_path
    end

    test "should get new when authenticated" do
      sign_in_as(@user)
      get new_games_player_url
      assert_response :success
    end

    test "a join link sends signed-out players to sign in and back" do
      get join_game_url("abc123")

      assert_redirected_to new_session_path
      post session_url, params: { email_address: @other_user.email_address, password: "password" }
      assert_redirected_to join_game_url("abc123")
    end

    test "a join link shows the game and needs no code" do
      sign_in_as(@other_user)

      get join_game_url("abc123")

      assert_response :success
      assert_select "h1", text: "Join #{@game.name}"
      assert_select "input[type=hidden][name='player[game_code]'][value=ABC123]"
      assert_select "input[name='player[password]']", count: 0
    end

    test "a join link asks for the password of a protected game" do
      @game.update!(password: "secret")
      sign_in_as(@other_user)

      get join_game_url("ABC123")

      assert_select "input[name='player[password]']"
    end

    test "a join link takes players already seated straight to the game" do
      sign_in_as(@user)

      get join_game_url("ABC123")

      assert_redirected_to game_path(@game)
    end

    test "a join link with an unknown code falls back to the code form" do
      sign_in_as(@other_user)

      get join_game_url("NOPE00")

      assert_response :success
      assert_select "input[type=text][name='player[game_code]'][value=NOPE00]"
      assert_equal "No game matches that link. Check the code with whoever sent it.", flash[:alert]
    end

    test "a join link for a started game says so instead of offering to join" do
      sign_in_as(@other_user)
      game = games(:playing_game)

      get join_game_url(game.game_code)

      assert_select "p", text: /already started/
      assert_select "form#new_player", count: 0
    end

    test "should join game with valid game code" do
      sign_in_as(@other_user)

      assert_difference("@game.players.count") do
        post games_players_url, params: { player: { game_code: "ABC123" } }
      end

      assert_redirected_to game_path(@game)
      assert @game.users.include?(@other_user)
    end

    test "should handle invalid game code" do
      sign_in_as(@user)

      assert_no_difference("Player.count") do
        post games_players_url, params: { player: { game_code: "INVALID" } }
      end

      assert_response :unprocessable_entity
      assert_select "div", text: /invalid game code/
    end

    test "should not allow joining same game twice" do
      sign_in_as(@user)

      assert_no_difference("Player.count") do
        post games_players_url, params: { player: { game_code: "ABC123" } }
      end

      assert_response :unprocessable_entity
    end

    test "should not allow joining full game" do
      full_game = games(:full_game)
      sign_in_as(users(:stranger_two))

      assert_no_difference("Player.count") do
        post games_players_url, params: { player: { game_code: "FULL01" } }
      end

      assert_response :unprocessable_entity
      assert_select "div", text: /is full/
    end

    test "should not allow joining started game" do
      sign_in_as(users(:stranger_two))

      assert_no_difference("Player.count") do
        post games_players_url, params: { player: { game_code: games(:started_game).game_code } }
      end

      assert_response :unprocessable_entity
      assert_select "div", text: /has already started/
    end

    test "should join password protected game with correct password" do
      sign_in_as(@other_user)
      @game.update!(password: "secret")

      assert_difference("@game.players.count") do
        post games_players_url, params: { player: { game_code: "ABC123", password: "secret" } }
      end

      assert_redirected_to game_path(@game)
    end

    test "should not join password protected game with wrong password" do
      sign_in_as(@other_user)
      @game.update!(password: "secret")

      assert_no_difference("Player.count") do
        post games_players_url, params: { player: { game_code: "ABC123", password: "wrong" } }
      end

      assert_response :unprocessable_entity
      assert_select "div", text: /is invalid/
    end

    test "should not join password protected game without password" do
      sign_in_as(@other_user)
      @game.update!(password: "secret")

      assert_no_difference("Player.count") do
        post games_players_url, params: { player: { game_code: "ABC123" } }
      end

      assert_response :unprocessable_entity
      assert_select "div", text: /is invalid/
    end

    test "should handle case insensitive game codes" do
      sign_in_as(@other_user)

      assert_difference("@game.players.count") do
        post games_players_url, params: { player: { game_code: "abc123" } }
      end

      assert_redirected_to game_path(@game)
    end

    test "should quit game" do
      sign_in_as(users(:two))
      player = players(:game_one_player_two)

      assert_difference("Player.count", -1) do
        delete games_player_url(player)
      end

      assert_redirected_to games_url
    end

    test "owner should kick player" do
      sign_in_as(@user)
      player = players(:game_one_player_two)

      assert_difference("Player.count", -1) do
        delete games_player_url(player)
      end

      assert_redirected_to game_url(@game)
    end

    test "non owner cannot kick others" do
      sign_in_as(users(:two))
      player = players(:one)

      assert_no_difference("Player.count") do
        delete games_player_url(player)
      end

      assert_response :not_found
    end

    test "cannot quit started game" do
      sign_in_as(users(:two))
      player = players(:started_game_player_two)

      assert_no_difference("Player.count") do
        delete games_player_url(player)
      end

      assert_response :unprocessable_entity
    end

    test "owner cannot kick after game started" do
      sign_in_as(users(:one))
      player = players(:started_game_player_two)

      assert_no_difference("Player.count") do
        delete games_player_url(player)
      end

      assert_response :unprocessable_entity
    end

    test "should require login for destroy" do
      player = players(:game_one_player_two)

      assert_no_difference("Player.count") do
        delete games_player_url(player)
      end

      assert_redirected_to new_session_url
    end
  end
end
