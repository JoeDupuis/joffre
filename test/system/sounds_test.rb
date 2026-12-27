require "application_system_test_case"

class SoundsTest < ApplicationSystemTestCase
  setup do
    @pace = Rails.configuration.x.table_pace
    Rails.configuration.x.table_pace = 0.4
    @game = games(:playing_game)
    @you = players(:playing_game_player_one)
    @you.user.update!(password: "password")
  end

  teardown { Rails.configuration.x.table_pace = @pace }

  test "cards sound when you play one and when the others do" do
    open_table

    find(".hand .slot.-playable", match: :first).click
    assert_played "card"
    assert_text "is playing…"

    play(3)
    assert_selector ".trick.-last > .slot.-filled", count: 4, wait: 5
    assert_played "card", "card", "card", "card"

    if @game.reload.active_player == @you
      find(".hand .slot.-playable", match: :first).click
    else
      play(1)
    end
    assert_played "card", "card", "card", "card", "sweep", "card"
  end

  test "lifting a card makes a sound and a card you cannot play knocks" do
    @game.play_card!(@you.cards.in_hand.blue.first)
    follower = @game.reload.active_player
    follower.user.update!(password: "password")
    open_table(@game, follower)

    page.driver.browser.action.move_to(first(".hand .slot.-playable").native).click_and_hold.move_by(30, -10).pause(duration: 0.2).release.perform
    assert_played "lift"

    find(".hand .slot.-dim", match: :first).click
    assert_played "lift", "refuse"
  end

  test "buttons click until sounds are turned off, and the choice is kept" do
    open_table

    find(".topbar .icon-button").click
    assert_played "button"
    within("#table-menu .language-row", text: "Sounds") { click_on "Off" }
    assert_played "button", "button"
    assert_selector "#table-menu .segment.-on[aria-pressed=true]", text: "Off"

    play(1)
    assert_selector ".trick > .slot.-filled", count: 1
    assert_selector "#table-menu .segment.-on[aria-pressed=true]", text: "Off"
    find("#table-menu button[aria-label='Close']").click
    assert_played "button", "button"

    visit settings_path
    assert_selector ".settings-panel .segment.-on", text: "Off"
    within(".settings-panel .language-row", text: "Sounds") { click_on "On" }
    assert_selector ".settings-panel .segment.-on", text: "On"
  end

  test "sounds can be turned off when the browser keeps no storage" do
    open_table
    execute_script "Storage.prototype.getItem = Storage.prototype.setItem = () => { throw new Error('blocked') }"

    find(".topbar .icon-button").click
    within("#table-menu .language-row", text: "Sounds") { click_on "Off" }
    assert_selector "#table-menu .segment.-on", text: "Off"
    find("#table-menu button[aria-label='Close']").click
    assert_played "button", "button"
  end

  test "a bid and a pass sound different" do
    game = games(:bidding_game)
    bidder = game.current_bidder
    bidder.user.update!(password: "password")
    open_table(game, bidder)

    find(".bid-button:not(.-pass)", match: :first).click
    assert_played "bid"
    wait_for_bid_by(bidder)

    game.reload.place_bid!(player: game.current_bidder, amount: nil)
    assert_played "bid", "pass"
  end

  private

  def open_table(game = @game, player = @you)
    game.players.update_all(seen_move: game.moves.maximum(:number) || 0)
    visit password_session_path
    fill_in "email_address", with: player.user.email_address
    fill_in "password", with: "password"
    click_on "Sign in"
    assert_text "Welcome to Joffre"
    visit game_path(game)
    assert_selector "#game-stream[connected]", visible: :all
    find(".topbar .hand-number").click
    execute_script <<~JS
      window.played = []
      document.addEventListener("sounds:play", (event) => window.played.push(event.detail.name))
    JS
  end

  def wait_for_bid_by(player)
    deadline = Time.current + 5
    sleep 0.05 until player.bids.any? || Time.current > deadline
    assert player.bids.any?
  end

  def assert_played(*names)
    deadline = Time.current + 5
    sleep 0.05 until evaluate_script("window.played").size >= names.size || Time.current > deadline
    assert_equal names, evaluate_script("window.played")
  end

  def play(count)
    count.times { @game.play_card!(@game.reload.active_player.playable_cards.first) }
  end
end
