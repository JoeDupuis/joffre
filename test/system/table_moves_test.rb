require "application_system_test_case"

class TableMovesTest < ApplicationSystemTestCase
  RECORD_FELT = <<~JS
    window.feltLog = []
    const count = () => document.querySelectorAll(".trick > .slot.-filled").length
    const note = () => {
      const last = window.feltLog.at(-1)
      if (last?.cards !== count()) window.feltLog.push({ cards: count(), at: Date.now() })
    }
    note()
    new MutationObserver(note).observe(document.querySelector(".stage"), { childList: true, subtree: true, attributes: true })
  JS

  setup do
    @pace = Rails.configuration.x.table_pace
    Rails.configuration.x.table_pace = 0.6
    @game = games(:playing_game)
    @you = players(:playing_game_player_one)
    @you.user.update!(password: "password")
  end

  teardown { Rails.configuration.x.table_pace = @pace }

  test "a tapped card lands on the table before the server answers" do
    open_table
    execute_script <<~JS
      const send = window.fetch
      window.fetch = async (...args) => {
        if (String(args[0]).endsWith("/plays")) await new Promise((resolve) => setTimeout(resolve, 1500))
        return send(...args)
      }
    JS

    play_from_hand

    assert_selector ".trick > .slot.-S.-filled", wait: 0.5
    assert_selector ".hand .slot", count: 7, wait: 0
    assert_equal 0, @game.moves.count

    assert_text "is playing…"
    assert_selector ".trick > .slot.-S.-filled", count: 1
    assert_equal 1, @game.moves.count
  end

  test "the table fills the window on wide screens" do
    open_table

    [ [ 1456, 1000 ], [ 1920, 1080 ], [ 2560, 1440 ], [ 3440, 1440 ] ].each do |size|
      page.current_window.resize_to(*size)
      left, right, top, bottom = evaluate_script(<<~JS)
        (() => {
          const stage = document.querySelector(".stage").getBoundingClientRect()
          return [ stage.left, innerWidth - stage.right, stage.top, innerHeight - stage.bottom ]
        })()
      JS
      [ left, right, top, bottom ].each { |gap| assert_in_delta 0, gap, 1, "gap at #{size.join("x")}" }
    end
  end

  test "sideways on a phone, the table reaches the edges and everything on it stays clear of the notch" do
    page.driver.browser.execute_cdp("Emulation.setSafeAreaInsetsOverride", insets: { left: 59, right: 59, bottom: 21 })
    open_table
    page.current_window.resize_to(852, 393)

    edges, content = evaluate_script(<<~JS)
      (() => {
        const gaps = (element) => { const box = element.getBoundingClientRect(); return [ box.left, innerWidth - box.right ] }
        const inside = [ ...document.querySelectorAll(".topbar > *, .seating, .hand .playing-card, .chat-button, .mic-button") ]
        return [ gaps(document.querySelector(".stage")), inside.filter((element) => element.checkVisibility()).map(gaps) ]
      })()
    JS

    edges.each { |gap| assert_in_delta 0, gap, 1 }
    assert_operator content.size, :>, 8
    content.each { |gaps| gaps.each { |gap| assert_operator gap, :>=, 50 } }
  ensure
    page.driver.browser.execute_cdp("Emulation.setSafeAreaInsetsOverride", insets: {})
  end

  test "a card that could not be sent goes back to the hand" do
    open_table
    execute_script <<~JS
      window.send = window.fetch
      window.fetch = (...args) => String(args[0]).endsWith("/plays") ? Promise.reject(new TypeError("offline")) : window.send(...args)
    JS

    play_from_hand

    assert_text "Your move didn't go through"
    assert_selector ".hand .slot.-playable", count: 8
    assert_no_selector ".trick > .slot.-filled"

    execute_script "window.fetch = window.send"
    play_from_hand
    assert_text "is playing…"
    assert_no_text "Your move didn't go through"
    assert_equal 1, @game.moves.count
  end

  test "going back to a game does not replay moves already watched" do
    open_table
    play_from_hand
    assert_text "is playing…"
    play(3)
    assert_selector ".trick.-last > .slot.-filled", count: 4
    play(1) unless @game.reload.active_player == @you
    wait_until { @you.reload.seen_move == @game.moves.maximum(:number) }

    execute_script "Turbo.visit('/games')"
    assert_no_selector ".table-app"
    execute_script "window.asked = []; const send = window.fetch; window.fetch = (...args) => { window.asked.push(String(args[0])); return send(...args) }"
    go_back
    assert_selector ".table-app"
    wait_until { evaluate_script("window.asked.some((url) => url.includes('/moves'))") }

    asked = evaluate_script("window.asked.filter((url) => url.includes('/moves?after='))")
    assert_equal [ @game.moves.maximum(:number).to_s ], asked.map { |url| url[/after=(\d+)/, 1] }.uniq
  end

  test "a move made before the connection is ready still shows" do
    sign_in
    execute_script <<~JS
      const send = WebSocket.prototype.send
      window.held = []
      WebSocket.prototype.send = function (...args) { window.held.push(() => send.apply(this, args)) }
      window.release = () => { WebSocket.prototype.send = send; window.held.forEach((go) => go()) }
      Turbo.visit("#{game_path(@game)}")
    JS
    assert_selector ".table-app"
    assert_selector ".hand .slot.-playable", count: 8
    sleep 0.5
    play(1)
    assert_no_selector ".trick > .slot.-filled", wait: 0.5

    execute_script "window.release()"
    assert_selector ".trick > .slot.-filled", count: 1
  end

  test "quick turns by others show one at a time" do
    open_table
    play_from_hand
    assert_text "is playing…"
    execute_script RECORD_FELT

    play(3)

    assert_selector ".trick.-last > .slot.-filled", count: 4, wait: 5
    log = evaluate_script("window.feltLog")
    assert_equal [ 1, 2, 3, 4 ], log.map { |entry| entry["cards"] }
    gaps = log.drop(1).each_cons(2).map { |before, after| after["at"] - before["at"] }
    assert gaps.all? { |gap| gap >= 300 }, "cards landed too close together: #{gaps}"
    assert_no_selector ".replay-bar"
  end

  test "a slow answer never makes the table go back a move" do
    open_table
    play_from_hand
    assert_text "is playing…"
    set_hidden(true)
    play(2)
    execute_script RECORD_FELT
    execute_script <<~JS
      const table = Stimulus.getControllerForElementAndIdentifier(document.querySelector(".table-app"), "live-table")
      const send = window.fetch
      const waiting = setInterval(() => {
        if (table.queue.length === 0) return
        clearInterval(waiting)
        window.fetch = async (...args) => {
          const response = await send(...args)
          if (!String(args[0]).includes("/moves")) return response
          await new Promise((resolve) => setTimeout(resolve, 2500))
          window.answered = true
          return response
        }
        table.sync({ after: 1 })
      }, 5)
    JS
    set_hidden(false)

    assert_selector ".trick > .slot.-filled", count: 3, wait: 5
    wait_until { evaluate_script("window.answered") }
    sleep 0.5
    assert_equal [ 1, 2, 3 ], evaluate_script("window.feltLog").map { |entry| entry["cards"] }
  end

  test "coming back plays what was missed, and it can be watched again" do
    play(3)
    open_table

    assert_selector ".replay-bar", text: "plays"
    assert_selector ".trick > .slot.-filled", count: 3, wait: 5
    assert_no_selector ".replay-bar"
    wait_until { @you.reload.seen_move == 3 }

    visit current_path
    assert_selector ".trick > .slot.-filled", count: 3
    assert_no_selector ".replay-bar"

    find(".replay-button").click
    assert_selector ".replay-bar"
    assert_selector ".trick > .slot.-filled", count: 1
    click_on "Skip"
    assert_selector ".trick > .slot.-filled", count: 3
    assert_no_selector ".replay-bar"
  end

  test "the last trick stays up before the result of the hand" do
    play(31)
    @game.players.update_all(seen_move: 31)
    open_table
    assert_selector ".trick > .slot.-filled", count: 3

    play(1)

    assert_selector ".trick.-last > .slot.-filled", count: 4
    assert_no_selector "#round-result"
    assert_selector "#round-result", wait: 5
  end

  test "the last missed move keeps its caption until the player touches their cards" do
    play_until_your_turn
    open_table
    last = @game.moves.order(:number).last.played_card

    assert_selector ".replay-bar", text: "plays #{I18n.t("games.table.suits.#{last.suite}")} #{last.rank}", wait: 10
    assert_no_selector ".you-strip"

    execute_script "document.querySelector('.hand .slot.-playable').dispatchEvent(new PointerEvent('pointerdown', { bubbles: true }))"
    assert_no_selector ".replay-bar", wait: 0.3
    assert_text "Your turn — play a card"
  end

  test "a single missed move is announced too" do
    play_until_your_turn
    @you.update!(seen_move: @game.moves.maximum(:number) - 1)
    open_table

    assert_selector ".replay-bar", text: "plays"
    assert_no_selector ".replay-bar", wait: 5
    assert_text "Your turn — play a card"
  end

  test "new bids wait until the result of the hand is closed" do
    play(32)
    @game.reload.place_bid!(player: @game.current_bidder, amount: 6)
    @game.players.update_all(seen_move: @game.moves.card.maximum(:number))
    open_table

    assert_selector "#round-result", wait: 5
    sleep 1.5
    assert_equal "0", evaluate_script("document.querySelectorAll('.auction .amount').length").to_s

    click_on "Next hand"
    assert_selector ".replay-bar", text: "6", wait: 5
    assert_selector ".auction .amount", text: "6"
  end

  test "a table left in the background catches up when it is shown again" do
    open_table
    play_from_hand
    assert_text "is playing…"
    set_hidden(true)
    play(2)
    sleep 0.5
    assert_selector ".trick > .slot.-filled", count: 1

    set_hidden(false)
    assert_selector ".trick > .slot.-filled", count: 3, wait: 5
  end

  test "skipping right after coming back to an open table shows the latest move" do
    open_table
    play_from_hand
    assert_text "is playing…"
    set_hidden(true)
    play(2)
    execute_script "const now = Date.now; Date.now = () => now() + 6000"
    set_hidden(false)

    click_on "Skip"
    assert_selector ".trick > .slot.-filled", count: 3, wait: 0.4
    assert_no_selector ".replay-bar"
  end

  test "the turn alert switch moves from the lobby to the menu when the game starts" do
    with_vapid_keys do
      lobby = Game.new(name: "Lobby alerts")
      seats = @game.players.order(:id).map(&:user)
      lobby.players.build(user: seats.first, owner: true, dealer: true, team: 1)
      lobby.save!
      seats.drop(1).each_with_index { |user, index| lobby.players.create!(user:, team: index.even? ? 2 : 1) }
      lobby.players.order(:id).each_with_index { |player, index| player.update!(team: index.even? ? 1 : 2) }

      sign_in
      visit game_path(lobby)
      assert_selector ".game-lobby .push-toggle", count: 1
      assert_selector "turbo-cable-stream-source[connected]", visible: :all

      lobby.reload.update!(status: :bidding)

      assert_selector ".table-app .bid-panel"
      assert_no_selector ".game-lobby", visible: :all
      assert_selector ".push-toggle", count: 1, visible: :all
      assert_selector ".table-app .push-toggle", count: 1, visible: :all
    end
  end

  test "the screen code stays clear of the bids on a small phone" do
    @game = games(:bidding_game)
    3.times { |raise| @game.place_bid!(player: @game.current_bidder, amount: 6 + raise) }
    @you = @game.current_bidder
    @you.user.update!(password: "password")
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: 360, height: 640, deviceScaleFactor: 1, mobile: false)
    open_table

    assert_selector ".seat .bubble", count: 3
    covered = evaluate_script(<<~JS)
      (() => {
        const code = document.querySelector(".table-reference").getBoundingClientRect()
        return [...document.querySelectorAll(".seat .token, .seat .bubble, .auction *")].filter((element) => {
          const box = element.getBoundingClientRect()
          return box.left < code.right && box.right > code.left && box.top < code.bottom && box.bottom > code.top
        }).length
      })()
    JS
    assert_equal 0, covered
    assert_selector ".table-reference"
  ensure
    page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride")
  end

  private

  def sign_in
    visit password_session_path
    fill_in "email_address", with: @you.user.email_address
    fill_in "password", with: "password"
    click_on "Sign in"
    assert_text "Welcome to Joffre"
  end

  def open_table
    sign_in
    visit game_path(@game)
    assert_selector ".table-app"
    assert_selector "#game-stream[connected]", visible: :all
  end

  def play_from_hand
    find(".hand .slot.-playable", match: :first).click
  end

  def play(count)
    count.times { @game.play_card!(@game.reload.active_player.playable_cards.first) }
  end

  def play_until_your_turn
    play(1)
    play(1) until @game.reload.active_player == @you
  end

  def set_hidden(hidden)
    execute_script <<~JS, hidden
      Object.defineProperty(document, "hidden", { configurable: true, value: arguments[0] })
      document.dispatchEvent(new Event("visibilitychange"))
    JS
  end

  def wait_until(timeout: 5)
    deadline = Time.current + timeout
    until yield
      flunk "timed out waiting for the server" if Time.current > deadline
      sleep 0.05
    end
  end
end
