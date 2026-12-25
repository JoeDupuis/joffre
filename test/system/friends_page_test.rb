require "application_system_test_case"

class FriendsPageTest < ApplicationSystemTestCase
  setup do
    @user = users(:one)
    @user.update!(password: "password")
    friendships(:one).accept!
    visit password_session_path
    fill_in "email_address", with: @user.email_address
    fill_in "password", with: "password"
    click_on "Sign in"
    assert_text "Welcome to Joffre"
  end

  test "a wrong code can be corrected in place" do
    10.times do |n|
      friend = User.create!(name: "Friend #{n}", email_address: "friend#{n}@example.com", password: "password")
      Friendship.create!(user: friend, friend: @user, pending: true).accept!
    end
    current_window.resize_to(500, 700)
    visit friendships_path
    fill_in "Their friend code or email", with: "NOTACODE"
    within("#add-friend") { click_on "Add" }

    assert_selector ".problem", text: "User not found"
    assert_selector ".problem", obscured: false
    assert_equal "friend_identifier", evaluate_script("document.activeElement.id")
    fill_in "Their friend code or email", with: users(:stranger_two).user_code
    within("#add-friend") { click_on "Add" }

    assert_selector "#sent-requests .name", text: users(:stranger_two).name
  end

  test "a friend shows as online while they have Joffre open" do
    visit friendships_path
    assert_selector "#friends .name", text: users(:two).name
    assert_no_selector ".online-label"

    users(:two).here!
    execute_script "document.dispatchEvent(new Event('visibilitychange'))"
    assert_selector ".online-label", text: "Online"
    assert_predicate @user.reload, :online?

    users(:two).update_columns(last_here_at: 2.minutes.ago)
    execute_script "document.dispatchEvent(new Event('visibilitychange'))"
    assert_no_selector ".online-label"
  end

  test "playing with a friend creates a game with their invitation" do
    visit friendships_path
    find("a[aria-label='Play with #{users(:two).name}']").click
    fill_in "Name", with: "Just us"
    click_on "Create Game"

    assert_selector ".player.-invited .name", text: users(:two).name
    assert_equal users(:two), Game.last.invitations.sole.user
  end
end
