require "test_helper"

class IphoneLinksControllerTest < ActionDispatch::IntegrationTest
  PATH = "/.well-known/apple-app-site-association"

  teardown do
    Rails.configuration.x.apple_push.team_id = nil
    Rails.configuration.x.old_host = nil
  end

  test "tells Apple which app may open game links" do
    Rails.configuration.x.apple_push.team_id = "TEAM123456"

    get PATH, headers: { "User-Agent" => "AASA-Bot/1.0.0" }

    assert_response :success
    assert_equal "application/json", response.media_type
    details = response.parsed_body.dig("applinks", "details").sole
    assert_equal [ "TEAM123456.ca.joffre.app" ], details["appIDs"]
    assert_includes details["components"], { "/" => "/join/*" }
  end

  test "answers at the old address without a redirect" do
    Rails.configuration.x.apple_push.team_id = "TEAM123456"
    Rails.configuration.x.old_host = "joffre.dupuis.io"
    host! "joffre.dupuis.io"

    get PATH
    assert_response :success
  end

  test "says nothing without an Apple team" do
    get PATH
    assert_response :not_found
  end

  test "a join page inside another iPhone app links to the app through the old address" do
    Rails.configuration.x.apple_push.team_id = "TEAM123456"
    Rails.configuration.x.old_host = "joffre.dupuis.io"
    sign_in_as(users(:stranger_two))
    game = games(:one)

    get join_game_path(game.game_code)
    assert_select "a[hidden][data-real-browser-phone-value=iphone][href='http://joffre.dupuis.io/join/#{game.game_code}']"
    assert_select "a[hidden][data-real-browser-phone-value=android][href^='intent://www.example.com/join/#{game.game_code}#Intent;']"
  end

  test "pages the app doesn't open get no app link" do
    Rails.configuration.x.apple_push.team_id = "TEAM123456"
    Rails.configuration.x.old_host = "joffre.dupuis.io"

    get new_session_path
    assert_select "[data-real-browser-phone-value=iphone]", 0

    assert_nil IphoneApp.link_for("https://joffre.ca/games/1?a=[|]")
  end
end
