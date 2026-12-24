require "test_helper"

class FeaturesControllerTest < ActionDispatch::IntegrationTest
  setup do
    users(:one).update!(admin: true)
    sign_in_as(users(:one))
  end

  test "admins find the switches in the settings" do
    get settings_url
    assert_select "a[href='#{features_path}']"

    I18n.available_locales.each do |locale|
      users(:one).update!(locale:)
      get features_url
      assert_select ".settings-panel", Feature::NAMES.size
    end
  end

  test "a switch goes on and off for everyone, signed out too" do
    patch feature_url("christmas_hats"), params: { everyone: "true" }
    assert_redirected_to features_path
    assert features(:christmas_hats).reload.everyone?

    reset!
    get password_session_url
    assert_select ".slot[data-portrait='red-0-glasses-christmas']"

    sign_in_as(users(:one))
    patch feature_url("christmas_hats"), params: { everyone: "false" }
    assert_not features(:christmas_hats).reload.everyone?
  end

  test "the presents look dresses every page and leaves with its switch" do
    get password_session_url
    assert_select "body[data-look='']"

    patch feature_url("christmas_presents"), params: { everyone: "true" }
    get root_url
    assert_select "body[data-look='presents']"
    assert_select "meta[name='theme-color'][content='#fff1d2']"

    reset!
    get password_session_url
    assert_select "body[data-look='presents']"
  end

  test "the last day can be set and cleared, and the page says when it is over" do
    patch feature_url("christmas_hats"), params: { ends_on: "2020-01-06" }
    assert_equal Date.new(2020, 1, 6), features(:christmas_hats).reload.ends_on
    follow_redirect!
    assert_select ".settings-panel .hint strong", 1

    patch feature_url("christmas_hats"), params: { ends_on: "" }
    assert_nil features(:christmas_hats).reload.ends_on
  end

  test "players are added by email, friend code or number, and removed" do
    three = User.create!(name: "Three", email_address: "three@example.com", password: "password")
    people = "#{users(:one).id}, TWO@example.com\n#{three.user_code.downcase} nobody@example.com 999999"
    post feature_members_url("christmas_hats"), params: { people: }

    assert_equal [ users(:one), users(:two), three ].sort_by(&:id), features(:christmas_hats).users.sort_by(&:id)
    assert_equal "3 players added.", flash[:notice]
    assert_match "nobody@example.com and 999999", flash[:alert]

    follow_redirect!
    assert_select ".silenced-list .person", 3

    delete feature_member_url("christmas_hats", users(:two))
    assert_not features(:christmas_hats).users.reload.include?(users(:two))
  end

  test "nothing is added when nobody matches" do
    assert_no_difference -> { FeatureMembership.count } do
      post feature_members_url("christmas_hats"), params: { people: "nobody@example.com" }
    end
    assert_nil flash[:notice]
    assert flash[:alert]
  end

  test "only admins get in, and only known switches exist" do
    patch feature_url("something_else"), params: { everyone: "true" }
    assert_response :not_found

    users(:one).update!(admin: false)
    get features_url
    assert_response :not_found
    patch feature_url("christmas_hats"), params: { everyone: "true" }
    assert_response :not_found
    post feature_members_url("christmas_hats"), params: { people: users(:one).email_address }
    assert_response :not_found
    delete feature_member_url("christmas_hats", users(:one))
    assert_response :not_found
    assert_not features(:christmas_hats).reload.on_for?(users(:one))
  end
end
