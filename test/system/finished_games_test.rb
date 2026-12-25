require "application_system_test_case"

class FinishedGamesTest < ApplicationSystemTestCase
  setup do
    @user = User.create!(name: "Alice", email_address: "alice@joffre.test", password: "password")
    @current = add_game("Friday night", :pending)
    guests = %w[ bob carol dave ].map { |name| User.create!(name: name.capitalize, email_address: "#{name}@joffre.test", password: "password") }
    3.times { |number| add_game("Old #{number}", :done, guests) }
    visit password_session_path
    fill_in "email_address", with: @user.email_address
    fill_in "password", with: "password"
    click_on "Sign in"
    within(".home-nav") { click_on "My Games" }
  end

  test "finished games open on tap and stay open through updates and removals" do
    assert_selector ".game-item", count: 1
    click_on "Finished games (3)"
    assert_selector ".finished-games .game-item", count: 3

    assert_selector "turbo-cable-stream-source[connected]", visible: :all, minimum: 2
    @current.update!(name: "Saturday night")
    @current.broadcast_refresh
    assert_text "Saturday night"
    assert_selector ".finished-games .game-item", count: 3

    within(".finished-games") { click_on "Remove from my list", match: :first }
    assert_text "Finished games (2)"
    assert_selector ".finished-games .game-item", count: 2

    click_on "Finished games (2)"
    assert_no_selector ".finished-games .game-item"
  end

  private

  def add_game(name, status, guests = [])
    game = Game.create!(name:, players: [ Player.new(user: @user, owner: true, dealer: true) ])
    guests.each { |guest| game.players.create!(user: guest) }
    game.update!(status: :bidding) if guests.any?
    game.update_column(:status, Game.statuses[status])
    game
  end
end
