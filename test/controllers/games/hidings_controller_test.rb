require "test_helper"

module Games
  class HidingsControllerTest < ActionDispatch::IntegrationTest
    setup do
      @game = games(:playing_game)
      sign_in_as(users(:two))
    end

    test "removes a finished game from the player's own list only" do
      @game.update!(status: :done)

      post game_hiding_url(@game)

      assert_redirected_to games_url
      assert_not_includes users(:two).listed_games, @game
      assert_includes users(:one).listed_games, @game
    end

    test "the finished games stay open after removing one" do
      @game.update!(status: :done)

      post game_hiding_url(@game), params: { finished: 40 }

      assert_redirected_to games_url(finished: 40)
    end

    test "a game in progress stays in the list" do
      post game_hiding_url(@game)

      assert_redirected_to games_url
      assert_includes users(:two).listed_games, @game
    end
  end
end
