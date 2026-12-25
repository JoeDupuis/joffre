require "test_helper"

class PlayersControllerTest < ActionDispatch::IntegrationTest
  setup do
    users(:one).update!(admin: true)
    sign_in_as(users(:one))
  end

  test "admins find the list in the settings and the switches" do
    [ settings_url, features_url ].each do |page|
      get page
      assert_select "a[href='#{players_path}']", 1
    end
  end

  test "lists every person with number, email and friend code, without bots" do
    bot = User.create!(name: "Robot", bot: true, email_address: "robot@bots.invalid", password: "password")

    I18n.available_locales.each do |locale|
      users(:one).update!(locale:)
      get players_url
      assert_select ".player-list > .player", User.humans.count
      assert_select "#user_#{bot.id}", 0
      assert_select "#user_#{users(:two).id}" do
        assert_select ".name", users(:two).name
        assert_equal [ users(:two).id.to_s, users(:two).email_address, users(:two).user_code ], css_select("#user_#{users(:two).id} dd").map(&:text)
      end
    end
  end

  test "a switch is added and removed from the list, and comes back to it" do
    two = users(:two)
    from_list = { "HTTP_REFERER" => players_url }
    get players_url
    assert_select "#user_#{two.id} form[action='#{feature_members_path("glasses_cards")}'] input[name=people][value='#{two.id}']", 1

    post feature_members_url("glasses_cards"), params: { people: two.id }, headers: from_list
    assert_redirected_to players_url
    assert Feature.named("glasses_cards").users.include?(two)

    follow_redirect!
    assert_select "#user_#{two.id} form[action='#{feature_member_path("glasses_cards", two)}']", 1
    delete feature_member_url("glasses_cards", two), headers: from_list
    assert_redirected_to players_url
    assert_not Feature.named("glasses_cards").users.include?(two)
  end

  test "a switch that has ended says so and can't be started again from the list" do
    Feature.named("glasses_cards").end_on(Date.new(2020, 1, 6))
    get players_url
    assert_select "#user_#{users(:two).id} .switch .note", /ended/
    assert_select "form[action='#{feature_members_path("glasses_cards")}']", 0
  end

  test "only admins get in" do
    users(:one).update!(admin: false)
    get players_url
    assert_response :not_found
    assert_no_match users(:two).email_address, response.body
    get settings_url
    assert_select "a[href='#{players_path}']", 0

    reset!
    get players_url
    assert_redirected_to new_session_path
  end
end
