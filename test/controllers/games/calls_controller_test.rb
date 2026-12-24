require "test_helper"

module Games
  class CallsControllerTest < ActionDispatch::IntegrationTest
    test "tells players how to connect" do
      sign_in_as(players(:playing_game_player_one).user)

      get game_call_url(games(:playing_game))

      assert_in_delta Time.current.to_f, response.parsed_body["now"], 60
      assert_equal [ { "urls" => [ "stun:stun.cloudflare.com:3478" ] } ], response.parsed_body["ice_servers"]
    end

    test "keeps other people out" do
      sign_in_as(users(:stranger_two))

      get game_call_url(games(:playing_game))

      assert_response :not_found
    end
  end
end
