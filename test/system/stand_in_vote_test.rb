require "application_system_test_case"

class StandInVoteTest < ApplicationSystemTestCase
  setup do
    @game = games(:playing_game)
    @host = players(:playing_game_player_one)
    @game.bids.create!(player: @host, amount: 6) if @game.bids.none?
    users(:two).update!(password: "password")
    users(:one).update!(password: "password")
  end

  test "the vote opens while the menu is up" do
    open_table(users(:two))
    @game.update_columns(turn_started_at: 5.minutes.ago + 8.seconds)
    visit game_path(@game)
    find("button[aria-label='Menu']").click
    assert_text "you can vote to have a bot play"
    assert_no_button "Vote for a bot"

    assert_button "Vote for a bot", wait: 10
    accept_confirm { click_on "Vote for a bot" }
    assert_text "Your vote for a bot is in."
    assert_predicate players(:playing_game_player_two).reload, :voted_for_stand_in?
  end

  test "a second yes from the table lets the bot play, and the host comes back" do
    @game.update_columns(turn_started_at: 6.minutes.ago)
    players(:playing_game_player_three).update!(voted_for_stand_in: true)
    open_table(users(:two))
    click_on "Yes"
    assert_no_button "Yes"
    assert_selector ".seat .bot-badge"
    assert_predicate @host.reload, :away?

    Capybara.using_session(:host) do
      open_table(users(:one))
      assert_text "A bot is playing for you"
      click_on "I'm back"
      assert_no_text "A bot is playing for you"
    end
    assert_no_selector ".seat .bot-badge"
  end

  private

  def open_table(user)
    visit password_session_path
    fill_in "email_address", with: user.email_address
    fill_in "password", with: "password"
    click_on "Sign in"
    assert_no_current_path password_session_path
    visit game_path(@game)
    assert_selector ".hand .slot"
  end
end
