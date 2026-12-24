require "application_system_test_case"

class InvitationsTest < ApplicationSystemTestCase
  setup do
    @alice, @bob, @carol = %w[Alice Bob Carol].map do |name|
      User.create!(name:, email_address: "#{name.downcase}@joffre.test", password: "password")
    end
    Friendship.create!(user: @alice, friend: @bob).accept!
    Friendship.create!(user: @alice, friend: @carol).accept!
    [ @alice, @bob, @carol ].each { |user| as(user) { sign_in(user) } }
  end

  test "friends answer an invite from their home screen while the lobby follows along" do
    as(@alice) do
      click_on "New Game"
      fill_in "Name", with: "Cards at noon"
      click_on "Create Game"
      within(".team:nth-child(2)") { click_on "Invite a friend", match: :first }
      within(".person", text: "Bob") { click_on "Invite" }
      within(".team:nth-child(2)") { assert_selector ".player.-invited", text: "Bob" }
      click_on "Invite friends"
      within(".person", text: "Carol") { click_on "Invite" }
      assert_text "Carol was invited."
      click_on "Back to the game"
      assert_selector ".player.-invited", count: 2
      click_on "Add a bot"
      assert_selector ".player", text: "Bot"
      assert_no_selector ".vacancy"
    end

    as(@bob) do
      assert_text "Alice invited you to play"
      click_on "Join"
      assert_selector ".team:nth-child(2) .player", text: "Bob"
    end

    as(@carol) do
      assert_text "Alice invited you to play"
      click_on "Decline"
      assert_text "Invite declined."
      assert_no_text "Alice invited you to play"
    end

    as(@alice) do
      assert_no_selector ".player.-invited"
      assert_text "Carol declined the invite."
      click_on "Add a bot"
      click_on "Start Game"
      assert_selector ".seat .name", text: "Bob"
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
