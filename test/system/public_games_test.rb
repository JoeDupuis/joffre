require "application_system_test_case"

class PublicGamesTest < ApplicationSystemTestCase
  setup do
    @ana, @bo, @cy = %w[Ana Bo Cy].map do |name|
      User.create!(name:, email_address: "#{name.downcase}@joffre.test", password: "password")
    end
    [ @ana, @bo, @cy ].each { |user| as(user) { sign_in(user) } }
  end

  test "strangers meet at a live table and start with bots" do
    as(@ana) do
      within("#way-in-quick") { click_on "Open a table" }
      assert_text "You're the first one here"
    end

    as(@bo) do
      within("#way-in-quick") do
        assert_text "1 person is waiting"
        click_on "Sit down"
      end
      assert_selector ".seat-row .name", text: "Ana"
    end

    as(@cy) { within("#way-in-quick") { assert_text "2 people are waiting" } }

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
      within("#way-in-quick") do
        assert_text "you can take a bot's seat"
        click_on "Sit down"
      end
      assert_selector ".seat .name", text: "Ana"
      assert_selector ".seat .name", text: "Bo"
      find("[aria-label=Menu]").click
      accept_confirm { click_on "Give up my seat" }
      assert_text "You gave up your seat."
    end

    as(@ana) { assert_selector ".seat .name", text: "Bot", count: 2 }
  end

  test "someone who would rather wait ends up at their own table" do
    as(@ana) { within("#way-in-slow") { click_on "Open a table" } }
    as(@bo) do
      within("#way-in-slow") { click_on "Sit down" }
      assert_selector ".seat-row .name", text: "Ana"
    end
    as(@ana) do
      assert_selector ".seat-row .name", text: "Bo"
      click_on "Start with bots"
    end
    as(@bo) do
      click_on "I'd rather wait"
      assert_text "OK, you keep waiting."
      assert_text "You're the first one here"
    end
    as(@ana) do
      assert_selector ".seat .name", text: "Bot", count: 3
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
  end
end
