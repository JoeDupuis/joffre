require "test_helper"

class AndroidLinksControllerTest < ActionDispatch::IntegrationTest
  test "tells Android's checker which app may open links and use passkeys" do
    get "/.well-known/assetlinks.json", headers: { "User-Agent" => "Mozilla/5.0 (compatible; Googlebot/2.1)" }

    assert_response :success
    assert_equal "application/json", response.media_type
    assert_equal "max-age=3600, public", response.headers["Cache-Control"]
    assert_equal AndroidApp.links.as_json, response.parsed_body
  end
end
