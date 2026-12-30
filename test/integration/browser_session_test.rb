require "test_helper"

class BrowserSessionTest < ActionDispatch::IntegrationTest
  setup do
    ActionController::Base.allow_forgery_protection = true
    @player = players(:playing_game_player_one)
    @game = @player.game
    sign_in_as(@player.user)
  end

  teardown { ActionController::Base.allow_forgery_protection = false }

  test "the page and the browser hold the same session id, in a cookie that ends with the browser" do
    get game_url(@game)

    assert_equal cookies["browser_session"], css_select("meta[name='browser-session']").first["content"]
    cookie = Array(response.headers["Set-Cookie"]).flat_map(&:lines).find { |line| line.start_with?("browser_session=") }
    assert_no_match(/expires|max-age/i, cookie)
  end

  test "a page from a closed browser is refused, and works with a new token" do
    get game_url(@game)
    token = page_token
    close_browser

    see_a_move(token)
    assert_response :unprocessable_entity
    assert_equal "1", response.headers[BrowserSession::REFUSED]
    assert_predicate response.headers["Set-Cookie"], :blank?

    get browser_session_url
    assert_equal "no-store", response.headers["Cache-Control"]
    assert_equal cookies["browser_session"], response.parsed_body["id"]
    see_a_move(response.parsed_body["token"])
    assert_response :no_content
  end

  test "a missing token or one from another browser is refused" do
    get game_url(@game)
    foreign = page_token
    reset!
    sign_in_as(@player.user)
    get game_url(@game)

    [ nil, foreign ].each do |token|
      see_a_move(token)
      assert_response :unprocessable_entity
    end
  end

  test "a page opened with the former long-lived cookie still works until a new page replaces it" do
    get game_url(@game)
    token = page_token
    jar = ActionDispatch::TestRequest.create.cookie_jar
    jar.encrypted[:forgery_token] = session[:_csrf_token]
    close_browser
    cookies["forgery_token"] = jar[:forgery_token]

    see_a_move(token)

    assert_response :no_content
    close_browser
    see_a_move(token)
    assert_response :no_content

    get game_url(@game)
    assert_predicate cookies["forgery_token"], :blank?
    see_a_move(page_token)
    assert_response :no_content
  end

  private

  def page_token
    css_select("meta[name='csrf-token']").first["content"]
  end

  def close_browser
    cookies.delete(Rails.application.config.session_options[:key])
    cookies.delete("browser_session")
  end

  def see_a_move(token)
    post game_sighting_url(@game), params: { move: 0 }, headers: { "X-CSRF-Token" => token }.compact
  end
end
