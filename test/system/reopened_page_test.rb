require "application_system_test_case"

class ReopenedPageTest < ApplicationSystemTestCase
  def self.expected_seconds(_test)
    6
  end

  setup do
    ActionController::Base.allow_forgery_protection = true
    @game = games(:playing_game)
    @player = @game.active_player
    @requests = Queue.new
    requests = @requests
    @listener = ActiveSupport::Notifications.subscribe("process_action.action_controller") do |event|
      requests << [ event.payload[:method], event.payload[:path].split("?").first, event.payload[:status] ]
    end
    visit password_session_path
    fill_in "email_address", with: @player.user.tap { |user| user.update!(password: "password") }.email_address
    fill_in "password", with: "password"
    click_on "Sign in"
    assert_text "Welcome to Joffre"
    visit game_path(@game)
    assert_selector "#sightings-stream[connected]", visible: :all
    assert_selector ".slot.-playable"
    wait_until_quiet
  end

  teardown do
    ActiveSupport::Notifications.unsubscribe(@listener)
    ActionController::Base.allow_forgery_protection = false
  end

  test "a saved table reopened after the browser closed renews itself before sending anything" do
    visit "/up"
    close_browser
    @requests.clear
    go_back

    assert_selector "#sightings-stream[connected]", visible: :all
    play_first_card

    assert_not_includes seen, [ "GET", game_path(@game), 200 ]
    assert_equal [ "GET", "/browser_session", 200 ], seen.first
    assert_played_once
  end

  test "a card tapped while the page renews itself is played once, without a second tap" do
    slow_down("/browser_session", 1500)
    close_browser
    @requests.clear
    play_first_card

    assert_played_once
  end

  test "a card is sent again by itself when only the token was lost" do
    execute_script <<~JS
      document.querySelector("meta[name='csrf-token']").content = "lost"
      document.querySelectorAll("input[name='authenticity_token']").forEach((input) => { input.value = "lost" })
    JS
    @requests.clear
    play_first_card

    assert_moved
    plays = seen.select { |method, path, _| [ method, path ] == [ "POST", game_plays_path(@game) ] }
    assert_equal [ 422, 204 ], plays.map(&:last)
  end

  test "a card tapped on a table that has moved on is not played" do
    slow_down("/browser_session", 1500)
    close_browser
    find(".slot.-playable", match: :first).click
    @game.play_card!(@player.playable_cards.last)

    sleep 2.5
    assert_includes seen, [ "POST", game_plays_path(@game), 422 ]
    assert_moved
  end

  test "a card still goes out by itself when the first renewal fails" do
    execute_script <<~JS
      let failed = false
      const respond = Response.prototype.json
      Response.prototype.json = function() {
        if (failed || !this.url.endsWith("/browser_session")) return respond.call(this)
        failed = true
        return Promise.reject(new TypeError("offline"))
      }
    JS
    close_browser
    play_first_card

    assert_moved
  end

  test "a browser that keeps no cookies is not asked forever" do
    execute_script "Object.defineProperty(document, 'cookie', { get: () => '' })"
    @requests.clear
    execute_script "for (let i = 0; i < 8; i++) fetch('/games/#{@game.id}/moves?after=0')"
    sleep 1

    assert_operator seen.count { |_, path, _| path == "/browser_session" }, :<=, 3
  end

  private

  def wait_until_quiet
    20.times do
      before = @requests.size
      sleep 0.8
      return if @requests.size == before
    end
    flunk "The table never stopped asking"
  end

  def seen
    Array.new(@requests.size) { @requests.pop }.tap { |all| all.each { |request| @requests << request } }
  end

  def session_cookie
    Rails.application.config.session_options[:key]
  end

  def close_browser
    @before = @game.moves.maximum(:number).to_i
    [ session_cookie, "browser_session" ].each { |name| page.driver.browser.manage.delete_cookie(name) }
  end

  def slow_down(path, delay)
    execute_script <<~JS, path, delay
      const [ path, delay ] = arguments
      const respond = Response.prototype.json
      Response.prototype.json = async function() {
        if (this.url.endsWith(path)) await new Promise((resolve) => setTimeout(resolve, delay))
        return respond.call(this)
      }
    JS
  end

  def play_first_card
    @before ||= @game.moves.maximum(:number).to_i
    find(".slot.-playable", match: :first).click
  end

  def assert_moved
    deadline = 6.seconds.from_now
    sleep 0.05 until @game.moves.reload.maximum(:number).to_i > @before || Time.current > deadline
    sleep 0.5
    assert_equal 1, @game.moves.reload.count { |move| move.number > @before }
  end

  def assert_played_once
    assert_moved
    assert_empty seen.select { |_, _, status| status == 422 }
    assert_equal 1, seen.count([ "POST", game_plays_path(@game), 204 ])
  end
end
