require "application_system_test_case"

class CollectTrickTest < ApplicationSystemTestCase
  WATCH_SLIDES = <<~JS
    window.slides = []
    new MutationObserver((changes) => changes.forEach(({ addedNodes }) => addedNodes.forEach((node) => {
      if (node.classList?.contains("collected-cards")) window.slides.push(node.children.length)
    }))).observe(document.querySelector(".stage"), { childList: true })
  JS

  setup do
    @pace = Rails.configuration.x.table_pace
    Rails.configuration.x.table_pace = 0.4
    @game = games(:playing_game)
  end

  teardown { Rails.configuration.x.table_pace = @pace }

  test "tapping a trick you won slides it into your score and it stays there" do
    play(4)
    open_table_as(winner)
    assert_selector ".trick > .slot.-filled", count: 4
    assert_selector ".team.-us .round", exact_text: "0"
    assert_text "Your turn — play a card"

    find(".trick > .collect").click

    assert_collected
    assert_equal [ 4 ], evaluate_script("window.slides")
    assert_no_selector ".collected-cards"
    assert_selector ".trick > .tag", text: "2 / 8"
    assert_selector ".previous-trick .card", count: 4
    assert_equal 4, @game.cards.played.count

    visit current_path
    assert_selector ".table-app"
    assert_collected

    find(".replay-button").click
    assert_selector ".trick > .slot.-filled", count: 4, wait: 5
    assert_selector ".trick > .collect"
  end

  test "playing your next card takes the trick away by itself" do
    play(4)
    open_table_as(winner)
    assert_selector ".trick > .slot.-filled", count: 4

    find(".hand .slot.-playable", match: :first).click

    assert_selector ".trick > .slot.-filled", count: 1
    assert_text "is playing…"
    assert_selector ".team.-us .round", exact_text: signed(1)
    assert_equal [ 4 ], evaluate_script("window.slides")
    assert_no_selector ".collected-cards"
  end

  test "a trick somebody else won leaves when they lead" do
    play(4)
    open_table_as(@game.players.where.not(team: winner.team).first)
    assert_selector ".trick > .slot.-filled", count: 4
    assert_no_selector ".trick > .collect"
    assert_selector ".team.-them .round", exact_text: "0"

    play(1)

    assert_selector ".trick > .slot.-filled", count: 1
    assert_selector ".team.-them .round", exact_text: signed(1)
    assert_equal [ 4 ], evaluate_script("window.slides")
  end

  test "a card that could not be sent comes back but the trick stays collected" do
    play(4)
    open_table_as(winner)
    execute_script <<~JS
      const send = window.fetch
      window.fetch = (...args) => String(args[0]).endsWith("/plays") ? Promise.reject(new TypeError("offline")) : send(...args)
    JS

    find(".hand .slot.-playable", match: :first).click

    assert_text "Your move didn't go through"
    assert_selector ".hand .slot.-playable", count: 7
    assert_collected
  end

  test "the last trick of a hand slides away before the result" do
    play(31)
    open_table_as(@game.players.first)
    assert_selector ".trick > .slot.-filled", count: 3

    play(1)

    assert_selector ".trick.-last > .slot.-filled", count: 4
    assert_no_selector "#round-result"
    assert_selector "#round-result", wait: 5
    assert_equal [ 4 ], evaluate_script("window.slides")
  end

  private

  def winner
    @game.reload.last_completed_trick.winner
  end

  def signed(sequence)
    ApplicationController.helpers.signed_points(@game.tricks.find_by!(sequence:).value)
  end

  def assert_collected
    assert_no_selector ".trick > .slot.-filled"
    assert_no_selector ".trick > .collect"
    assert_selector ".team.-us .round", exact_text: signed(1)
  end

  def play(count)
    count.times { @game.play_card!(@game.reload.active_player.playable_cards.first) }
  end

  def open_table_as(player)
    player.user.update!(password: "password")
    @game.players.update_all(seen_move: @game.moves.maximum(:number))
    visit new_session_path
    fill_in "email_address", with: player.user.email_address
    fill_in "password", with: "password"
    click_on "Sign in"
    assert_text "Welcome to Joffre"
    visit game_path(@game)
    assert_selector "#game-stream[connected]", visible: :all
    execute_script WATCH_SLIDES
  end
end
