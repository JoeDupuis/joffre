require "application_system_test_case"

class TwoScreensTest < ApplicationSystemTestCase
  def self.expected_seconds(_test)
    6
  end

  setup do
    @pace = Rails.configuration.x.table_pace
    Rails.configuration.x.table_pace = 1
    @game = games(:playing_game)
    @you = players(:playing_game_player_one)
    @you.user.update!(password: "password")
  end

  teardown { Rails.configuration.x.table_pace = @pace }

  test "a computer left in the background jumps to where the phone is" do
    on(:computer) do
      open_table
      set_hidden(true)
    end
    play(20)
    see_everything
    play(1)

    on(:computer) do
      assert_equal "0", shown
      record_moves
      execute_script "const now = Date.now; Date.now = () => now() + 6000"
      set_hidden(false)
      assert_shown 21
      assert_equal %w[20 21], evaluate_script("window.moves")
    end
  end

  test "nothing is replayed when the phone already showed it all" do
    on(:computer) do
      open_table
      set_hidden(true)
    end
    play(20)
    see_everything

    on(:computer) do
      record_moves
      execute_script "const now = Date.now; Date.now = () => now() + 6000"
      set_hidden(false)
      assert_shown 20, wait: 1
      assert_equal %w[20], evaluate_script("window.moves")
      assert_no_selector ".replay-bar"
    end
  end

  test "skipping on the phone skips on the open computer" do
    play(12)
    @you.update_columns(seen_move: 0)
    on(:computer) { open_table }
    on(:phone) do
      open_table
      click_on "Skip"
      assert_shown 12, wait: 1
    end

    on(:computer) do
      assert_shown 12, wait: 1
      assert_no_selector ".replay-bar"
    end
  end

  test "a trick that already left the computer does not come back on the phone" do
    play(4)
    see_everything
    on(:computer) do
      open_table
      assert_no_selector ".trick > .slot.-filled"
    end
    wait_until { @you.reload.cleared_move == 4 }

    on(:phone) do
      open_table
      assert_no_selector ".trick > .slot.-filled", wait: 0
    end
  end

  test "a hand result closed on the phone closes on the computer" do
    play(32)
    see_everything
    on(:computer) do
      open_table
      assert_selector "#round-result"
    end
    on(:phone) do
      open_table
      click_on "Next hand"
    end

    on(:computer) do
      assert_no_selector "#round-result"
      visit current_path
      assert_selector ".table-app"
      assert_no_selector "#round-result"
    end
  end

  test "a hand result closed while the phone was offline closes on the computer later" do
    play(32)
    see_everything
    on(:computer) do
      open_table
      assert_selector "#round-result"
    end
    on(:phone) do
      open_table
      execute_script "window.send = window.fetch; window.fetch = (...args) => String(args[0]).endsWith('/sighting') ? Promise.reject(new TypeError('offline')) : window.send(...args)"
      click_on "Next hand"
      sleep 0.5
    end
    on(:computer) { assert_selector "#round-result" }
    on(:phone) { execute_script "window.fetch = window.send; window.dispatchEvent(new Event('online'))" }
    on(:computer) { assert_no_selector "#round-result" }
  end

  private

  def on(screen, &)
    using_session(screen, &)
  end

  def open_table(player = @you)
    visit password_session_path
    fill_in "email_address", with: player.user.email_address
    fill_in "password", with: "password"
    click_on "Sign in"
    assert_text "Welcome to Joffre"
    visit game_path(@game)
    assert_selector "#game-stream[connected]", visible: :all
    assert_selector "#sightings-stream[connected]", visible: :all
  end

  def play(count)
    count.times { @game.play_card!(@game.reload.active_player.playable_cards.first) }
  end

  def see_everything
    @game.players.update_all(seen_move: @game.moves.maximum(:number))
  end

  def wait_until(timeout: 5)
    deadline = Time.current + timeout
    until yield
      flunk "timed out waiting for the server" if Time.current > deadline
      sleep 0.05
    end
  end

  def shown
    find(".table-app")["data-live-table-move-value"]
  end

  def assert_shown(number, **)
    assert_selector(".table-app[data-live-table-move-value='#{number}']", **)
  end

  def record_moves
    execute_script <<~JS
      window.moves = []
      new MutationObserver(() => window.moves.push(document.querySelector(".table-app").dataset.liveTableMoveValue))
        .observe(document.querySelector(".table-app"), { attributeFilter: ["data-live-table-move-value"] })
    JS
  end

  def set_hidden(hidden)
    execute_script <<~JS, hidden
      Object.defineProperty(document, "hidden", { configurable: true, value: arguments[0] })
      document.dispatchEvent(new Event("visibilitychange"))
    JS
  end
end
