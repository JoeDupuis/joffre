require "application_system_test_case"

class PublicGamesTest < ApplicationSystemTestCase
  def self.expected_seconds(_test)
    9
  end

  setup do
    @ana, @bo, @cy = %w[Ana Bo Cy].map do |name|
      User.create!(name:, email_address: "#{name.downcase}@joffre.test", password: "password")
    end
    [ @ana, @bo, @cy ].each { |user| as(user) { sign_in(user) } }
  end

  test "strangers meet at a live table and start with bots" do
    as(@ana) do
      within("#way-in") { click_on "Open a table" }
      assert_text "You're the first one here"
    end

    as(@bo) do
      within("#way-in") do
        assert_text "1 person is waiting"
        click_on "Sit down"
      end
      assert_selector ".seat-row .name", text: "Ana"
    end

    as(@cy) { within("#way-in") { assert_text "2 people are waiting" } }

    as(@ana) do
      assert_selector ".seat-row .name", text: "Bo"
      click_on "Start with bots"
      assert_text "You asked to start with bots"
      assert_selector ".countdown", text: /\d+ s/
    end

    as(@bo) do
      assert_text "Ana wants to start now with bots"
      click_on "Let's go"
      assert_selector ".seat .name", text: "Ana"
    end

    as(@ana) { assert_selector ".seat .name", text: "Bo" }

    as(@cy) do
      within("#way-in") do
        assert_text "you can take a bot's seat"
        click_on "Sit down"
      end
      assert_selector ".seat .name", text: "Ana"
      assert_selector ".seat .name", text: "Bo"
      find("[aria-label=Menu]").click
      accept_confirm { click_on "Give up my seat" }
      assert_text "You no longer have a seat at that table."
    end

    as(@ana) { assert_selector ".seat .avatar img[src*='/bots/']", count: 2 }
  end

  test "the chat works after coming back to a waiting table" do
    as(@ana) do
      within("#way-in") { click_on "Open a table" }
      assert_text "You're the first one here"
    end
    as(@bo) { within("#way-in") { click_on "Sit down" } }

    as(@ana) do
      assert_selector ".seat-row .name", text: "Bo"
      assert_no_difference "ErrorReport.count" do
        game = @ana.games.last
        click_on "My Games"
        assert_current_path games_path
        game.messages.create!(user: @bo, phrase: "hello")
        find("a[href='#{game_path(game)}']").click
        assert_selector ".seat-row .name", text: "Bo"
        assert_selector ".chat-opener .count-badge", text: "1"
        find(".chat-opener").click
        assert_selector ".message.-them, .message.-us", count: 1
        find(".chat .close").click
        assert_no_selector ".chat"
      end
    end
  end

  test "someone who would rather wait ends up at their own table" do
    as(@ana) { within("#way-in") { click_on "Open a table" } }
    as(@bo) do
      within("#way-in") { click_on "Sit down" }
      assert_selector ".seat-row .name", text: "Ana"
    end
    as(@ana) do
      assert_selector ".seat-row .name", text: "Bo"
      click_on "Start with bots"
    end
    as(@bo) do
      click_on "I'd rather wait"
      assert_text "OK, you keep waiting at this table."
      assert_text "You're the first one here"
    end
    as(@ana) do
      assert_selector ".seat .avatar img[src*='/bots/']", count: 3
    end
  end

  test "someone moved to a fuller table follows along and still counts as there" do
    quick = Matchmaking.new
    full = [ @ana, @bo, users(:one), users(:two) ].map { |user| quick.seat!(user) }.last
    as(@cy) do
      within("#way-in") { click_on "Open a table" }
      assert_text "You're the first one here"
      quick.give_up_seat!(full, users(:one))

      assert_text "Everyone is here!"
      assert_current_path game_path(full)
      seat = full.players.find_by!(user: @cy)
      seat.update_columns(waiting_at: 1.minute.ago)
      page.execute_script("document.dispatchEvent(new Event('visibilitychange'))")
      assert_selector ".seat-row", text: "Ana"
      Timeout.timeout(5) { sleep 0.1 until seat.reload.waiting_at > 30.seconds.ago }
    end
  end

  private

  def as(user, &)
    Capybara.using_session(user.name, &)
  end

  def sign_in(user)
    visit password_session_path
    fill_in "email_address", with: user.email_address
    fill_in "password", with: "password"
    click_on "Sign in"
    assert_text "Welcome to Joffre"
    click_on "Public Game"
    assert_selector ".way-in", count: 1
  end
end
