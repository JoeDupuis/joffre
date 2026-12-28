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
      assert_select "tbody tr", User.humans.count
      assert_select "#user_#{bot.id}", 0
      assert_select "#user_#{users(:two).id}" do
        [ users(:two).name, users(:two).id, users(:two).email_address, users(:two).user_code ].each do |value|
          assert_select "[data-value='#{value}']", /#{value}/
        end
      end
    end
  end

  test "shows each player's groups and switches, and where a switch comes from" do
    group = Group.create!(name: "Testers")
    group.add([ users(:two) ])
    Feature.named("bot_banter").groups << group
    Feature.named("all_in_bot").add([ users(:two) ])

    get players_url
    assert_select "#user_#{users(:two).id}[data-groups='#{group.id}'][data-switches='all_in_bot bot_banter']" do
      assert_equal [ "Testers", "Fernande, the all-in bot", "Bots talk in the table chat (Testers)" ], css_select("#user_#{users(:two).id} .chip").map(&:text)
    end
    assert_select "#user_#{users(:one).id} .chip", 0
  end

  test "shows the devices each player signed in on, latest first" do
    player = users(:two)
    player.sessions.create!(user_agent: "Mozilla/5.0 (Windows NT 10.0; Win64; x64)", updated_at: 3.days.ago)
    player.sessions.create!(user_agent: "Mozilla/5.0 (Linux; Android 16; Pixel 9)", updated_at: 1.day.ago)
    player.sessions.create!(user_agent: "Mozilla/5.0 (Linux; Android 10; K)", updated_at: 2.days.ago)
    player.passkeys.create!(external_id: "theirs", public_key: "key", host: "www.example.com", user_agent: "Mozilla/5.0 (iPad; CPU OS 18_0 like Mac OS X)", updated_at: 4.days.ago)

    get players_url
    assert_select "#user_#{player.id} [data-value='Android, Windows, iPad']", "Android, Windows, iPad"
    assert_select "#user_#{player.id}[data-search$='Android Windows iPad']", 1
  end

  test "tells the app from a browser, and drops the older sign-ins that could not" do
    iphone = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_1 like Mac OS X)"
    player = users(:two)
    player.sessions.create!(user_agent: "Joffre/app #{iphone}", updated_at: 1.day.ago)
    player.sessions.create!(user_agent: "Joffre/browser #{iphone}", updated_at: 2.days.ago)
    player.sessions.create!(user_agent: iphone, updated_at: 3.days.ago)
    player.sessions.create!(user_agent: "Mozilla/5.0 (Linux; Android 10; K)", updated_at: 4.days.ago)

    get players_url
    assert_select "#user_#{player.id} [data-value='iPhone app, iPhone browser, Android']", 1
  end

  test "says which switches have ended and which are on for everyone" do
    Feature.named("glasses_cards").switch(true)
    Feature.named("bot_banter").add([ users(:two) ])
    Feature.named("bot_banter").end_on(Date.new(2020, 1, 6))

    get players_url
    assert_select "#user_#{users(:two).id} .chip", "Bots talk in the table chat, ended"
    assert_select "#switch option[value=glasses_cards]", "Zero cards with glasses, on for everyone"
  end

  test "a link can pick the filters and the group to add to" do
    group = Group.create!(name: "Testers")
    get players_url(group: group.id, switch: "bot_banter", to: "group-#{group.id}")
    assert_select "#group option[selected][value='#{group.id}']", 1
    assert_select "#switch option[selected][value=bot_banter]", 1
    assert_select "#selection_to option[selected][value='group-#{group.id}']", 1
  end

  test "shows each player's picture, or initials without one" do
    Photo.take(users(:two), picture_upload)

    get players_url
    assert_select "#user_#{users(:two).id} button.picture[data-picture-src-param='#{player_photo_path(users(:two).reload.photo_key)}'] img", 1
    assert_select "#user_#{users(:one).id} button.picture", 0
    assert_select "#user_#{users(:one).id} .avatar", users(:one).name.first.upcase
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
    assert_redirected_to new_session_path(back: players_path)
  end
end
