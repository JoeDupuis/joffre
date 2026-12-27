require "application_system_test_case"

class PlayerAdminTest < ApplicationSystemTestCase
  setup do
    @admin = users(:one)
    @admin.update!(admin: true, password: "password", name: "Zoé")
    users(:two).update!(name: "Hélène")
    visit password_session_path
    fill_in "email_address", with: @admin.email_address
    fill_in "password", with: "password"
    click_on "Sign in"
    assert_no_current_path password_session_path
  end

  test "a new group is filled from the list and gets a switch" do
    visit groups_path
    fill_in "New group", with: "Family"
    click_on "Make the group"
    assert_text "The group is made."

    fill_in "Search", with: "helene"
    assert_selector "tbody tr", count: 1
    find("[aria-label='Tick Hélène']").check
    fill_in "Search", with: "ONE@example"
    find("[aria-label='Tick Zoé']").check
    assert_text "2 ticked"
    assert_text "(1 hidden by the search)"
    click_on "Add"

    assert_text "2 players added to Family."
    assert_field "Search", with: "ONE@example"
    assert_selector "tbody tr", count: 1
    assert_text "0 ticked"
    assert_select "selection_to", selected: "Family"

    fill_in "Search", with: ""
    select "In no group", from: "Group"
    assert_no_selector "tbody th", text: "Hélène"
    select "Family", from: "Group"
    assert_selector "tbody tr", count: 2
    assert_current_path(/group=\d+/)

    visit features_path
    find("button[aria-label='Bots talk in the table chat: Family']").click
    assert_selector "button[aria-pressed=true][aria-label='Bots talk in the table chat: Family']"
    assert Feature.on?(:bot_banter, users(:two))
  end

  test "the list sorts, and ticking them all takes only those shown" do
    visit players_path
    assert_equal "Zoé", names.last
    click_on "Name"
    assert_equal "Zoé", names.first
    click_on "Email"
    assert_equal "No Friends User", names.first

    fill_in "Search", with: "stranger"
    find("[aria-label='Tick all the players shown']").check
    assert_text "2 ticked"
    fill_in "Search", with: "nobody at all"
    assert_text "Nobody matches."
    click_on "Untick all"
    assert_text "0 ticked"
    assert_button "Add", disabled: true
  end

  test "the answer shows even far down a long list" do
    30.times { |n| User.create!(name: "Player #{n}", email_address: "p#{n}@example.com", password: "password") }
    Group.create!(name: "Family")
    visit players_path
    select "Family", from: "selection_to"
    last = find("[aria-label='Tick Zoé']")
    scroll_to last
    last.check
    click_on "Add"

    message = find("#flash-messages .flash-alert", text: "One player added to Family.")
    top, bottom, height = message.evaluate_script("[this.getBoundingClientRect().top, this.getBoundingClientRect().bottom, innerHeight]")
    assert_operator page.evaluate_script("scrollY"), :>, 200
    assert_operator top, :>=, 0
    assert_operator bottom, :<=, height
  end

  test "tapping a picture shows it large" do
    Photo.create!(user: users(:two), source: :own, image: picture)
    users(:two).update!(photo_key: "helene")
    visit players_path
    assert_no_selector ".picture-dialog"

    find("[aria-label='See Hélène’s picture']").click
    within ".picture-dialog" do
      assert_text "Hélène"
      shown = find("img")
      assert_equal player_photo_path("helene"), URI(shown[:src]).path
      assert_operator shown.evaluate_script("this.getBoundingClientRect().width"), :>=, 256
      click_on "Close"
    end
    assert_no_selector ".picture-dialog"
    assert_text "0 ticked"
  end

  private

  def names
    all("tbody th .label").map(&:text)
  end
end
