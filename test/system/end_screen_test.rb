require "application_system_test_case"

class EndScreenTest < ApplicationSystemTestCase
  SCORES = [ [ 0, 8, 10, 0 ], [ 2, 6, 7, 3 ], [ 3, 8, 3, -8 ], [ 3, 8, 10, -8 ], [ 2, 7, -7, 7 ], [ 0, 8, 12, -2 ], [ 3, 6, 9, 1 ] ]

  def self.expected_seconds(_test)
    5
  end

  teardown { page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride") }

  test "the whole score history fits on an iPad" do
    open_end_screen(810, 1048)

    assert_selector "#game-over .score-history tbody tr", count: 7
    assert_no_selector "#game-over .rounds.-more"
    assert_operator bottom_of("tbody tr:last-child"), :<=, bottom_of(".rounds") + 1
  end

  test "on a small phone only the score history scrolls and it fades until its last round" do
    open_end_screen(390, 700)

    assert_selector "#game-over .rounds.-more"
    assert evaluate_script("(({ scrollHeight, clientHeight }) => scrollHeight <= clientHeight)(document.querySelector('#game-over > .body'))")

    execute_script("document.querySelector('#game-over .rounds').scrollTop = 9999")

    assert_no_selector "#game-over .rounds.-more"
    assert_operator bottom_of("tbody tr:last-child"), :<=, bottom_of(".rounds") + 1
  end

  private

  def open_end_screen(width, height)
    game = games(:playing_game)
    seats = game.players.order(:order).to_a
    SCORES.each.with_index(1) do |(seat, bid_amount, *scores), number|
      scores.each.with_index(1) do |score, team|
        game.round_scores.create!(number:, team:, score:, points_taken: score.abs, bidder: seats[seat], bid_amount:)
      end
    end
    game.update!(status: :done)

    user = seats.first.user
    user.update!(password: "password")
    visit password_session_path
    fill_in "email_address", with: user.email_address
    fill_in "password", with: "password"
    click_on "Sign in"
    assert_text "Welcome to Joffre"
    resize_window_to(width, height)
    visit game_path(game)
    assert_selector "#game-over"
  end

  def resize_window_to(width, height)
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width:, height:, deviceScaleFactor: 2, mobile: true)
  end

  def bottom_of(part)
    evaluate_script("document.querySelector('#game-over #{part}').getBoundingClientRect().bottom")
  end
end
