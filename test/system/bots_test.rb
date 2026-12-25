require "application_system_test_case"

class BotsTest < ApplicationSystemTestCase
  setup do
    @user = User.create!(name: "Alice", email_address: "alice@joffre.test", password: "password")
  end

  test "one person plays a whole hand with three bots" do
    visit password_session_path
    fill_in "email_address", with: @user.email_address
    fill_in "password", with: "password"
    click_on "Sign in"
    click_on "New Game"
    fill_in "Name", with: "Solo"
    click_on "Create Game"
    click_on "Fill empty seats"
    assert_text "Bots added."
    click_on "Start Game"
    assert_selector ".seat .avatar img[src*='/bots/']", count: 3
    assert_selector ".flash-alert", text: "Game started."

    game = Game.find_by!(name: "Solo")
    seat = game.players.find_by!(user: @user)
    assert_no_selector ".flash-alert", wait: 8
    assert_text "Your turn — make a bid"
    game.highest_bid ? click_on("Pass") : click_on(game.minimum_bid.to_s)

    8.times do |played|
      assert_selector ".hand .slot", count: 8 - played
      assert_text "Your turn — play a card"
      find(".hand .slot.-playable", match: :first).click
    end

    within("#round-result") { assert_text(/hand 1/i) }
    assert_equal 8, seat.reload.cards.in_hand.count
  end

  [ %w[ Fernande Thérèse Lucette ], %w[ Thérèse Fernande Rosaire ], %w[ Lucette Gérard Fernande ] ].each do |names|
    test "the names #{names.to_sentence} fit on one line on a phone" do
      visit password_session_path
      fill_in "email_address", with: @user.email_address
      fill_in "password", with: "password"
      click_on "Sign in"
      assert_text "New Game"

      game = game_with(names)
      assert_names_fit game
      visit "about:blank"
      game.place_bid!(player: game.turn_player, amount: (7 unless game.highest_bid)) while game.reload.bidding?
      assert_names_fit game
    ensure
      page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride")
    end
  end

  private

  def game_with(names)
    game = Game.create!(name: "Names")
    [ @user, *names.map { |name| Bot.named("#{name} Bot") } ].each_with_index do |user, index|
      game.players.create!(user:, owner: index.zero?, team: index % 2 + 1)
    end
    game.reload.tap { |ready| ready.update!(status: :bidding) }
  end

  def assert_names_fit(game)
    [ [ 320, 568 ], [ 390, 844 ] ].each do |width, height|
      page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width:, height:, deviceScaleFactor: 1, mobile: true)
      visit game_path(game)
      assert_selector ".seat .name", count: 3
      assert_empty names_that_do_not_fit, "#{game.status} at #{width}x#{height}"
    end
  end

  def names_that_do_not_fit
    evaluate_script(<<~JS)
      [ ...document.querySelectorAll(".seat .dev-clickable-name") ].filter((name) => {
        const words = document.createRange()
        words.selectNodeContents(name)
        const lines = new Set([ ...words.getClientRects() ].map((box) => Math.round(box.top)))
        return lines.size > 1 || name.scrollWidth > name.clientWidth
      }).map((name) => `${name.closest(".seat").className}: ${name.textContent.trim()} ${name.clientWidth}/${name.scrollWidth}`)
    JS
  end
end
