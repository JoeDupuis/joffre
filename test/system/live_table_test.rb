require "application_system_test_case"

class LiveTableTest < ApplicationSystemTestCase
  setup do
    @game = games(:playing_game)
    @viewer = @game.play_order.third
  end

  test "a move that arrives while the page is loading still shows up" do
    sign_in(@viewer.user)
    visit game_path(@game)
    assert_selector "turbo-cable-stream-source[connected]", visible: :all
    slow_down_page_loads(1500)

    play_next_card
    assert_selector "body[data-loading]"
    play_next_card

    assert_text "Your turn — play a card", wait: 10
  end

  test "a table left right after the game starts is live again on return" do
    sign_in(@viewer.user)
    click_on "New Game"
    fill_in "Name", with: "There and back"
    click_on "Create Game"
    click_on "Fill empty seats"
    assert_text "Bots added."
    click_on "Start Game"
    assert_selector "#sightings-stream[connected]", visible: :all
    assert_selector ".table-app"
    table = page.current_path

    execute_script "Turbo.visit('/people/#{users(:two).id}')"
    assert_no_selector ".table-app"
    execute_script "Turbo.visit(arguments[0])", table

    assert_selector ".table-app"
    assert_selector "#game-stream[connected]", visible: :all
    assert_selector "#sightings-stream[connected]", visible: :all
  end

  test "a table that missed an update catches up by itself" do
    sign_in(@viewer.user)
    visit game_path(@game)
    assert_selector "#game-stream[connected]", visible: :all
    lose_updates

    2.times { play_next_card }

    assert_text "Your turn — play a card", wait: 10
    assert_selector "#game-stream[connected]", visible: :all
  end

  test "a card tapped on a screen that is behind is not played, and the screen catches up" do
    player = open_table_on_your_turn
    lose_updates
    hold_page_loads
    play_next_card
    play_next_card until @game.reload.active_player == player
    saved = player.cards.in_hand.count

    execute_script "document.querySelector('.hand').requestSubmit([...document.querySelectorAll('.hand .slot.-playable')].at(-1))"
    execute_script "window.releasePageLoads()"

    assert_text "This screen was behind, so your move didn't count."
    assert_equal saved, player.cards.in_hand.count
    assert_selector ".table-app[data-live-table-move-value='#{@game.turn_number}']", wait: 10
    assert_selector ".hand .slot", count: saved
  end

  test "a move that arrives while a form is being sent still shows up" do
    sign_in(@viewer.user)
    visit game_path(@game)
    assert_selector "turbo-cable-stream-source[connected]", visible: :all
    slow_down_page_loads(1500)

    find("button[aria-label='Menu']").click
    accept_confirm { click_on "Vote to end the game" }
    assert_selector "body[data-loading]"
    play_next_card
    play_next_card

    assert_text "Your turn — play a card", wait: 10
    assert_predicate @viewer.reload, :voted_to_end?
  end

  test "the X in the corner of the menu stays put while the menu scrolls, and closes it" do
    sign_in(@viewer.user)
    @viewer.user.update!(locale: "fr")
    visit game_path(@game)
    current_window.resize_to(500, 700)

    find("button[aria-label='Menu']").click
    corner = find("#table-menu button[aria-label='Fermer']")
    assert_equal corner, evaluate_script("document.activeElement")
    execute_script("document.querySelector('#table-menu .body').scrollTop = 300")
    assert_operator evaluate_script("document.querySelector('#table-menu .body').scrollTop"), :>, 0
    assert_in_delta 24, distance_from_menu_top(corner), 1

    corner.click
    assert_no_selector "#table-menu"
  end

  test "a message that something went wrong stays on the table, one that all is well leaves" do
    open_table_on_your_turn
    show_messages
    assert_no_selector ".flash-alert.-success", wait: 8
    assert_selector ".flash-alert.-danger"
  end

  test "messages stay on the pages that are not a table" do
    sign_in(@viewer.user)
    show_messages
    sleep 5
    assert_selector ".flash-alert.-success"
    assert_selector ".flash-alert.-danger"
  end

  test "a message from the waiting room leaves once the game starts" do
    @game.update!(status: :pending)
    sign_in(@viewer.user)
    visit game_path(@game)
    assert_text "Teams (4/4 players)"
    assert_selector "turbo-cable-stream-source[connected]", visible: :all
    show_messages
    perform_enqueued_jobs { @game.update!(status: :bidding) }

    assert_selector ".table-app"
    assert_no_selector ".flash-alert.-success", wait: 8
    assert_selector ".flash-alert.-danger"
  end

  test "one tap plays a card" do
    player = open_table_on_your_turn

    touch(0, 0)

    assert_selector ".hand .slot", count: 7
    assert_saved_hand_of 7, player
  end

  test "a card dragged to the middle is played, even when the table refreshes on the way" do
    player = open_table_on_your_turn
    card = first(".hand .slot.-playable").value.to_i

    touch(0, -60, -150, hold: true)
    assert_selector ".hand .slot.-held.-ready", count: 1
    assert_text "Let go to play"
    @game.touch
    perform_enqueued_jobs { @game.broadcast_refresh }
    sleep 1
    assert_selector ".hand .slot.-held", count: 1
    assert_equal 8, player.cards.in_hand.count

    let_go
    assert_selector ".trick > .slot.-S.-filled"
    assert_selector ".hand .slot", count: 7
    assert_saved_hand_of 7, player
    assert_equal 1, player.cards.find(card).trick.sequence
  end

  test "letting go of a card that a click already played does nothing more" do
    player = open_table_on_your_turn
    execute_script "window.crashes = []; window.addEventListener('error', (event) => window.crashes.push(event.message))"

    touch(0, hold: true)
    assert_selector ".hand .slot.-held", count: 1
    execute_script "document.querySelector('.hand .slot.-held').click()"
    assert_selector ".hand .slot", count: 7
    let_go

    assert_saved_hand_of 7, player
    assert_empty evaluate_script("window.crashes")
  end

  test "a short flick up plays a card" do
    player = open_table_on_your_turn

    touch(0, -40, -80, pause: 15)

    assert_selector ".hand .slot", count: 7
    assert_saved_hand_of 7, player
  end

  test "a card that is not brought to the middle goes back to the hand" do
    player = open_table_on_your_turn

    touch(0, 25, 40)
    assert_no_selector ".hand .slot.-held"
    touch(0, -100, -150, -20, -10)
    assert_no_selector ".hand .slot.-held"
    assert_text "Your turn — play a card"

    sleep 0.5
    assert_selector ".hand .slot.-playable", count: 8
    assert_equal 8, player.cards.in_hand.count
  end

  test "a card can be dragged with the mouse, and putting it back does not play it" do
    player = open_table_on_your_turn
    mouse = page.driver.browser.action

    mouse.move_to(first(".hand .slot.-playable").native).click_and_hold.move_by(40, -20).pause(duration: 0.2).move_by(-40, 20).pause(duration: 0.2).release.perform
    sleep 0.5
    assert_equal 8, player.cards.in_hand.count

    mouse = page.driver.browser.action
    mouse.move_to(first(".hand .slot.-playable").native).click_and_hold.move_by(80, -250).pause(duration: 0.2).release.perform
    assert_selector ".hand .slot", count: 7
    assert_saved_hand_of 7, player
  end

  test "a card does not stay on the mouse when its release was missed" do
    player = open_table_on_your_turn
    mouse = page.driver.browser.action

    mouse.move_to(first(".hand .slot.-playable").native).click_and_hold.move_by(0, -200).perform
    assert_selector ".hand .slot.-held.-ready"
    execute_script "window.dispatchEvent(new PointerEvent('pointermove', { pointerId: 1, buttons: 0 }))"
    assert_no_selector ".hand .slot.-held"

    page.driver.browser.action.release.perform
    sleep 0.5
    assert_equal 8, player.cards.in_hand.count
  end

  test "a rematch started by one player is offered to the others" do
    @game.update!(status: :done)
    sign_in(@viewer.user)
    visit game_path(@game)
    assert_button "Rematch"

    @game.rematch!(@game.owner)
    click_on "Go to the rematch"

    assert_text "Teams (4/4 players)"
    assert_current_path game_path(@game.reload.rematch)
  end

  test "a new game shows up in the list by itself" do
    sign_in(@viewer.user)
    visit games_path
    assert_no_selector "turbo-cable-stream-source:not([connected])", visible: :all
    game = Game.create!(name: "Just added")

    Player.create!(game:, user: @viewer.user)

    assert_text "Just added"
  end

  private

  def lose_updates
    execute_script <<~JS
      window.addEventListener("turbo:before-stream-render", (event) => {
        event.preventDefault()
        event.stopImmediatePropagation()
      }, { capture: true })
    JS
  end

  def open_table_on_your_turn
    player = @game.active_player
    sign_in(player.user)
    visit game_path(@game)
    assert_text "Your turn — play a card"
    assert_selector "#game-stream[connected]", visible: :all
    player
  end

  def show_messages
    messages = ApplicationController.helpers.then { |helpers| helpers.flash_message("notice", "Done.") + helpers.flash_message("alert", "Failed.") }
    execute_script("document.getElementById('flash-messages').innerHTML = arguments[0]", messages)
    assert_selector ".flash-alert.-success"
    assert_selector ".flash-alert.-danger"
  end

  def touch(*heights, pause: 100, hold: false)
    box = evaluate_script(<<~JS)
      (({ left, top }) => ({ x: left + 12, y: top + 40 }))(document.querySelector(".hand .slot.-playable").getBoundingClientRect())
    JS
    @touch_time = Time.now.to_f
    heights.each_with_index do |height, index|
      send_touch(index.zero? ? "touchStart" : "touchMove", [ { x: box["x"], y: box["y"] + height } ])
      sleep pause / 1000.0
      @touch_time += pause / 1000.0
    end
    let_go unless hold
  end

  def let_go
    send_touch("touchEnd", [])
  end

  def send_touch(type, points)
    page.driver.browser.execute_cdp("Input.dispatchTouchEvent", type:, touchPoints: points, timestamp: @touch_time)
  end

  def play_next_card
    game = Game.find(@game.id)
    perform_enqueued_jobs { game.play_card!(game.active_player.playable_cards.first) }
  end

  def sign_in(user)
    visit password_session_path
    fill_in "email_address", with: user.email_address
    fill_in "password", with: "password"
    click_on "Sign in"
    assert_text "Welcome to Joffre"
  end

  def assert_saved_hand_of(count, player)
    deadline = Time.current + 5
    sleep 0.05 until player.cards.in_hand.count == count || Time.current > deadline
    assert_equal count, player.cards.in_hand.count
  end

  def distance_from_menu_top(element)
    evaluate_script("arguments[0].getBoundingClientRect().top - document.querySelector('#table-menu').getBoundingClientRect().top", element)
  end

  def hold_page_loads
    execute_script <<~JS
      const released = new Promise((resolve) => { window.releasePageLoads = resolve })
      const read = Response.prototype.text
      Response.prototype.text = async function() {
        const text = await read.call(this)
        if (this.url.includes("/moves")) await released
        return text
      }
    JS
  end

  def slow_down_page_loads(milliseconds)
    execute_script(<<~JS, milliseconds)
      const delay = arguments[0]
      const load = window.fetch
      window.fetch = async (...request) => {
        const response = await load(...request)
        document.body.dataset.loading = "true"
        await new Promise((resolve) => setTimeout(resolve, delay))
        return response
      }
    JS
  end
end
