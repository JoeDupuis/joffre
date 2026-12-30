require "test_helper"

class ReopenedPageTest < ActionDispatch::IntegrationTest
  setup do
    ActionController::Base.allow_forgery_protection = true
    @player = players(:playing_game_player_one)
    @game = @player.game
    sign_in_as(@player.user)
  end

  teardown { ActionController::Base.allow_forgery_protection = false }

  test "a page still works after the browser was closed and reopened" do
    get game_url(@game)
    cookies.delete(Rails.application.config.session_options[:key])

    post game_sighting_url(@game), params: { move: 0 }, headers: { "X-CSRF-Token" => page_token }

    assert_response :no_content
  end

  test "a page opened before the lasting cookie existed still works" do
    lasting = ApplicationController.csrf_token_storage_strategy
    ApplicationController.csrf_token_storage_strategy = ActionController::RequestForgeryProtection::SessionStore.new
    get game_url(@game)
    assert_nil cookies[LastingForgeryToken::COOKIE.to_s]
    ApplicationController.csrf_token_storage_strategy = lasting

    post game_sighting_url(@game), params: { move: 0 }, headers: { "X-CSRF-Token" => page_token }

    assert_response :no_content
  ensure
    ApplicationController.csrf_token_storage_strategy = lasting
  end

  test "a missing or foreign token is still refused" do
    get game_url(@game)
    foreign = page_token
    reset!
    sign_in_as(@player.user)
    get game_url(@game)

    [ {}, { "X-CSRF-Token" => foreign } ].each do |headers|
      post game_sighting_url(@game), params: { move: 0 }, headers: headers
      assert_response :unprocessable_entity
    end
  end

  test "the lasting cookie outlives the browser and can't be read by scripts" do
    get game_url(@game)

    cookie = Array(response.headers["Set-Cookie"]).flat_map(&:lines).find { |line| line.start_with?("#{LastingForgeryToken::COOKIE}=") }
    assert_match(/expires=/i, cookie)
    assert_match(/httponly/i, cookie)
    assert_match(/samesite=lax/i, cookie)
  end

  private

  def page_token
    css_select("meta[name='csrf-token']").first["content"]
  end
end
