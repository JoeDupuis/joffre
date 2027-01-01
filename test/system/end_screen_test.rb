require "application_system_test_case"

class EndScreenTest < ApplicationSystemTestCase
  SCORES = [ [ 0, 8, 10, 0 ], [ 2, 6, 7, 3 ], [ 3, 8, 3, -8 ], [ 3, 8, 10, -8 ], [ 2, 7, -7, 7 ], [ 0, 8, 12, -2 ], [ 3, 6, 9, 1 ] ]

  def self.expected_seconds(_test)
    5
  end

  test "a long score history fades out until its last round is reached" do
    open_end_screen

    assert_selector "#game-over .score-history tbody tr", count: 7, visible: :all
    assert_operator last_round_bottom, :>, list_bottom
    assert_equal "sticky", evaluate_script("getComputedStyle(document.querySelector('#game-over > .body'), '::after').position")

    execute_script("document.querySelector('#game-over > .body').scrollTop = 9999")

    fade = evaluate_script("parseFloat(getComputedStyle(document.querySelector('#game-over > .body'), '::after').height)")
    assert_operator last_round_bottom, :<=, list_bottom - fade + 1
  end

  private

  def open_end_screen
    game = games(:playing_game)
    seats = game.players.order(:order).to_a
    SCORES.each.with_index(1) do |(seat, bid_amount, *scores), number|
      scores.each.with_index(1) do |score, team|
        game.round_scores.create!(number:, team:, score:, points_taken: score.abs, bidder: seats[seat], bid_amount:)
      end
    end
    cards = seats.map.with_index(2) { |seat, rank| { "player_id" => seat.id, "suite" => "blue", "rank" => rank } }
    game.update!(status: :done, last_hand_trick: { "winner_id" => seats.first.id, "value" => 1, "cards" => cards })

    user = seats.first.user
    user.update!(password: "password")
    visit password_session_path
    fill_in "email_address", with: user.email_address
    fill_in "password", with: "password"
    click_on "Sign in"
    assert_text "Welcome to Joffre"
    resize_window_to(810, 1048)
    visit game_path(game)
    assert_selector "#game-over"
  end

  def resize_window_to(width, height)
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width:, height:, deviceScaleFactor: 2, mobile: true)
  end

  def last_round_bottom
    evaluate_script("document.querySelector('#game-over tbody tr:last-child').getBoundingClientRect().bottom")
  end

  def list_bottom
    evaluate_script("document.querySelector('#game-over > .body').getBoundingClientRect().bottom")
  end
end
