require "application_system_test_case"

class ScreenTransitionsTest < ApplicationSystemTestCase
  setup do
    @user = User.create!(name: "Alice", email_address: "alice@joffre.test", password: "password")
    @game = Game.create!(name: "Friday night", minimum_bid: 6, max_score: 41, players: [ Player.new(user: @user, owner: true, dealer: true) ])
    visit password_session_path
    fill_in "email_address", with: @user.email_address
    fill_in "password", with: "password"
    click_on "Sign in"
    assert_text "Welcome to Joffre"
    wait_for_stillness
    record_transitions
  end

  test "screens move forward, back and sideways depending on where they sit" do
    go("forward") { within(".home-nav") { click_on "My Games" } }
    go("fade") { within(".masthead") { click_on "Friends" } }
    go("fade") { within(".masthead") { click_on "My Games" } }
    go("forward") { click_on "Friday night" }
    go("back") { page.go_back }
    go("fade") { within(".masthead") { click_on "Settings" } }
    go("forward") { click_on "Edit account" }
    go("back") { click_on "Back to Settings" }
    go("back") { within(".masthead") { click_on "Joffre" } }
    go("forward") { within(".hero") { click_on "Settings" } }
  end

  test "the table rises when the game starts and sinks when leaving it" do
    go("forward") { within(".home-nav") { click_on "My Games" } }
    go("forward") { click_on "Friday night" }
    assert_selector "#game-stream[connected]", visible: :all
    3.times { |seat| @game.players.create!(user: User.create!(name: "Guest #{seat}", email_address: "guest#{seat}@joffre.test", password: "password")) }

    @game.reload.broadcast_refresh
    assert_text "Guest 2"
    assert_empty transitions

    go("raise") { click_on "Start Game" }
    assert_selector ".table-app"
    find("button[aria-label='Menu']").click
    go("lower") { within("#table-menu") { click_on "Back to My Games" } }
    assert_selector ".game-item", text: "Friday night"
  end

  private

  def go(kind)
    yield
    wait_for_stillness { transitions.any? }
    assert_equal [ kind ], transitions
    page.execute_script("window.transitions = []")
  end

  def transitions
    page.evaluate_script("window.transitions")
  end

  def record_transitions
    page.execute_script(<<~JS)
      window.transitions = []
      const start = document.startViewTransition.bind(document)
      document.startViewTransition = (change) => {
        window.transitions.push(document.documentElement.dataset.transition)
        return start(change)
      }
    JS
  end

  def wait_for_stillness
    deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + 5
    until (!block_given? || yield) && page.has_no_css?("html[data-transition], html[aria-busy]", wait: 0)
      flunk "the screen never settled" if Process.clock_gettime(Process::CLOCK_MONOTONIC) > deadline
      sleep 0.05
    end
  end
end
