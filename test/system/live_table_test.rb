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

  test "a first touch lifts a card and a second one plays it" do
    player = @game.active_player
    sign_in(player.user)
    visit game_path(@game)
    assert_text "Your turn — play a card"

    touch_first_playable_card
    assert_selector ".hand .slot.-lifted", count: 1
    assert_text "Tap again to play"
    assert_equal 8, player.cards.in_hand.count

    @game.touch
    perform_enqueued_jobs { @game.broadcast_refresh_later }
    sleep 1
    assert_selector ".hand .slot.-lifted", count: 1

    touch_first_playable_card
    assert_selector ".hand .slot", count: 7
    assert_equal 7, player.cards.in_hand.count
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

  def touch_first_playable_card
    execute_script(<<~JS)
      document.querySelector(".hand .slot.-playable").dispatchEvent(
        new PointerEvent("click", { pointerType: "touch", detail: 1, bubbles: true, cancelable: true })
      )
    JS
  end

  def play_next_card
    game = Game.find(@game.id)
    perform_enqueued_jobs { game.play_card!(game.active_player.playable_cards.first) }
  end

  def sign_in(user)
    visit new_session_path
    fill_in "email_address", with: user.email_address
    fill_in "password", with: "password"
    click_on "Sign in"
    assert_text "Welcome to Joffre"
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
