require "application_system_test_case"

class CollectTrickTest < ApplicationSystemTestCase
  def self.expected_seconds(_test)
    6
  end

  WATCH_SLIDES = <<~JS
    window.slides = []
    new MutationObserver((changes) => changes.forEach(({ addedNodes }) => addedNodes.forEach((node) => {
      if (node.classList?.contains("collected-cards")) window.slides.push(node.children.length)
    }))).observe(document.querySelector(".stage"), { childList: true })
  JS

  WATCH_LANDING = <<~JS
    const middle = (element) => {
      const box = element.getBoundingClientRect()
      return [ box.left + box.width / 2, box.top + box.height / 2 ]
    }
    const animate = Element.prototype.animate
    Element.prototype.animate = function (...args) {
      const animation = animate.apply(this, args)
      if (this.closest(".collected-cards")) {
        const { currentTime } = animation
        animation.currentTime = animation.effect.getComputedTiming().duration * 0.94
        window.landed = middle(this)
        animation.currentTime = currentTime
      }
      return animation
    }
    window.landing = (places) => places.filter((place) => document.querySelector(place)).sort((a, b) => {
      const [ first, second ] = [ a, b ].map((place) => {
        const [ x, y ] = middle(document.querySelector(place))
        return Math.hypot(x - window.landed[0], y - window.landed[1])
      })
      return first - second
    })[0]
  JS

  setup do
    @pace = Rails.configuration.x.table_pace
    Rails.configuration.x.table_pace = 1
    @game = games(:playing_game)
  end

  teardown { Rails.configuration.x.table_pace = @pace }

  test "tapping a trick you won slides it toward you and it stays there" do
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
    assert_collected
    assert_no_selector ".replay-bar"
  end

  test "a hidden last trick leaves nothing behind once it is collected" do
    @game.update!(hide_last_trick: true)
    play(4)
    open_table_as(winner)
    assert_selector ".trick > .slot.-filled", count: 4
    assert_no_selector ".previous-trick", visible: :all

    find(".trick > .collect").click

    assert_collected
    assert_equal [ 4 ], evaluate_script("window.slides")
    assert_no_selector ".collected-cards"
    assert_selector ".trick > .tag", text: "2 / 8"
    assert_no_selector ".trick .playing-card, .won-flash, .previous-trick", visible: :all
    assert_no_selector ".replay-button"

    find(".hand .slot.-playable", match: :first).click
    assert_selector ".trick > .slot.-filled", count: 1
    assert_text "is playing…"
    assert_no_selector ".previous-trick", visible: :all
  end

  test "a hidden trick you led over stays gone after a reload even if your card was not sent" do
    @game.update!(hide_last_trick: true)
    play(4)
    open_table_as(winner)
    execute_script <<~JS
      const send = window.fetch
      window.fetch = (...args) => String(args[0]).endsWith("/plays") ? Promise.reject(new TypeError("offline")) : send(...args)
    JS
    find(".hand .slot.-playable", match: :first).click
    assert_text "Your move didn't go through"
    Timeout.timeout(5) { sleep 0.1 until winner.cleared_move == 4 }

    visit current_path
    assert_selector ".table-app"
    assert_no_selector ".trick .playing-card", visible: :all
  end

  test "with the last trick hidden, each missed trick is shown once when you come back" do
    @game.update!(hide_last_trick: true)
    play(9)
    you = @game.players.first
    open_table_as(you, seen: 3)

    assert_selector "[data-live-table-move-value='9']", wait: 30
    assert_equal [ 4, 4 ], evaluate_script("window.slides")
    Timeout.timeout(5) { sleep 0.1 until you.reload.cleared_move == 8 }
    assert_no_selector ".previous-trick", visible: :all
  end

  test "with the presents look a trick is tied with a bow on its way to the winner" do
    Feature.named("christmas_presents").switch(true)
    play(4)
    open_table_as(winner)
    execute_script("new MutationObserver(() => window.parcel ||= document.querySelector('.gift-parcel')?.querySelectorAll('.playing-card, .gift-bow').length).observe(document.querySelector('.stage'), { childList: true, subtree: true })")

    find(".trick > .collect").click

    assert_collected
    assert_no_selector ".collected-cards", wait: 5
    assert_equal 5, evaluate_script("window.parcel")
    assert_text "Your turn — play a card"
  end

  test "a trick you won leaves by itself and stays away" do
    3.times { @game.play_card!(@game.reload.active_player.playable_cards.min_by(&:rank)) }
    you = @game.reload.active_player
    last_card = @game.cards.find_by!(suite: @game.trump_suit, rank: 7)
    you.playable_cards.first.update!(player: last_card.player)
    last_card.update!(player: you)
    open_table_as(you)
    find(".hand .slot[value='#{last_card.id}']").click
    assert_selector ".trick > .slot.-S.-winner"

    assert_collected
    assert_equal [ 4 ], evaluate_script("window.slides")
    assert_equal 4, @game.cards.played.count

    visit current_path
    assert_selector ".table-app"
    assert_collected
    sleep 0.5
    assert_operator @game.players.maximum(:cleared_move), :>=, 4
  end

  test "somebody else's trick leaves by itself before they lead" do
    play(4)
    open_table_as(@game.players.where.not(team: winner.team).first)
    assert_selector ".trick > .slot.-filled", count: 4

    assert_no_selector ".trick > .slot.-filled"
    assert_selector ".team.-them .round", exact_text: signed(1)
    assert_equal [ 4 ], evaluate_script("window.slides")

    play(1)
    assert_selector ".trick > .slot.-filled", count: 1
    assert_equal [ 4 ], evaluate_script("window.slides")
  end

  test "a trick slides toward the player who won it" do
    play(4)
    @game.players.each do |player|
      using_session("player #{player.id}") do
        open_table_as(player)
        execute_script WATCH_LANDING
        assert_no_selector ".trick > .slot.-filled"

        goal = player == winner ? ".handbar" : ".seat[data-player='#{winner.id}'] .avatar"
        assert_equal goal, evaluate_script("window.landing(#{[ ".handbar", *@game.players.map { |other| ".seat[data-player='#{other.id}'] .avatar" } ].to_json})")
      end
    end
  end

  test "a trick leaves by itself without a connection" do
    play(4)
    open_table_as(winner)
    execute_script <<~JS
      window.fetch = () => Promise.reject(new TypeError("offline"))
      for (const hidden of [true, false]) {
        Object.defineProperty(document, "hidden", { configurable: true, value: hidden })
        document.dispatchEvent(new Event("visibilitychange"))
      }
    JS
    assert_selector ".trick > .slot.-filled", count: 4

    assert_collected
  end

  test "each missed trick leaves by itself when you come back" do
    play(9)
    open_table_as(@game.players.first, seen: 3)

    assert_selector "[data-live-table-move-value='9']", wait: 30
    assert_equal [ 4, 4 ], evaluate_script("window.slides")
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

  test "with the presents look your old cards are gone by the time your next card lands" do
    Feature.named("christmas_presents").switch(true)
    play(4)
    open_table_as(winner)
    execute_script <<~JS
      new MutationObserver(() => {
        const layer = document.querySelector(".collected-cards")
        if (!layer || window.clearing) return
        window.clearing = Math.max(...layer.getAnimations({ subtree: true }).map((animation) => animation.effect.getComputedTiming().endTime))
        window.wrapped = Boolean(layer.querySelector(".gift-parcel"))
      }).observe(document.querySelector(".stage"), { childList: true })
    JS

    find(".hand .slot.-playable", match: :first).click

    assert_selector ".trick > .slot.-filled", count: 1
    assert_no_selector ".collected-cards"
    assert_operator evaluate_script("window.clearing"), :<=, 300
    assert_not evaluate_script("window.wrapped")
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

  def open_table_as(player, seen: @game.moves.maximum(:number))
    player.user.update!(password: "password")
    @game.players.update_all(seen_move: seen)
    visit password_session_path
    fill_in "email_address", with: player.user.email_address
    fill_in "password", with: "password"
    click_on "Sign in"
    assert_text "Welcome to Joffre"
    visit game_path(@game)
    assert_selector "#game-stream[connected]", visible: :all
    execute_script WATCH_SLIDES
  end
end
