require "test_helper"

module Games
  class ReplacementsControllerTest < ActionDispatch::IntegrationTest
    setup do
      @game = games(:playing_game)
      @newcomer = users(:stranger_two)
      @seat = players(:playing_game_player_four)
      Friendship.create!(user: users(:one), friend: @newcomer, pending: false)
    end

    test "the owner can hand a seat to a friend" do
      sign_in_as(users(:one))

      post game_replacements_url(@game), params: { replacement: { player_id: @seat.id, user_id: @newcomer.id } }

      assert_redirected_to @game
      assert_equal @newcomer, @seat.reload.user
    end

    test "the owner handing over their own seat goes back to the games list" do
      sign_in_as(users(:one))
      owner_seat = players(:playing_game_player_one)

      post game_replacements_url(@game), params: { replacement: { player_id: owner_seat.id, user_id: @newcomer.id } }

      assert_redirected_to games_path
      assert_equal @newcomer, owner_seat.reload.user
      assert_equal @newcomer, @game.reload.owner
    end

    test "a non-owner cannot hand over a seat" do
      sign_in_as(users(:two))

      post game_replacements_url(@game), params: { replacement: { player_id: @seat.id, user_id: @newcomer.id } }

      assert_response :not_found
      assert_equal users(:stranger_one), @seat.reload.user
    end

    test "cannot hand a seat to a stranger" do
      sign_in_as(users(:one))
      Friendship.where(friend: @newcomer).destroy_all

      post game_replacements_url(@game), params: { replacement: { player_id: @seat.id, user_id: @newcomer.id } }

      assert_redirected_to @game
      assert_not_nil flash[:alert]
      assert_equal users(:stranger_one), @seat.reload.user
    end

    test "the new player can open the game" do
      sign_in_as(users(:one))
      post game_replacements_url(@game), params: { replacement: { player_id: @seat.id, user_id: @newcomer.id } }

      sign_in_as(@newcomer)
      get game_url(@game)

      assert_response :success
    end

    test "the owner sees the swap form" do
      sign_in_as(users(:one))

      get game_url(@game)

      assert_select "form[action='#{game_replacements_path(@game)}']", count: 4
    end

    test "other players do not see the swap form" do
      sign_in_as(users(:two))

      get game_url(@game)

      assert_select "form[action='#{game_replacements_path(@game)}']", count: 0
    end
  end
end
