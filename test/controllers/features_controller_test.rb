require "test_helper"

class FeaturesControllerTest < ActionDispatch::IntegrationTest
  include ActionView::RecordIdentifier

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
      assert_select "#switches tbody tr", Feature::NAMES.size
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
    assert_select "#switches .ended", 1

    patch feature_url("christmas_hats"), params: { ends_on: "" }
    assert_nil features(:christmas_hats).reload.ends_on
  end

  test "a switch goes on and off for a group" do
    group = Group.create!(name: "Testers")
    group.add([ users(:two) ])

    2.times { post feature_groups_url("christmas_hats"), params: { group_id: group.id } }
    assert_redirected_to features_path
    assert Feature.on?(:christmas_hats, users(:two))
    assert_not Feature.on?(:christmas_hats, users(:one))
    follow_redirect!
    assert_select "form[action='#{feature_group_path("christmas_hats", group)}'] button[aria-pressed=true]", 1

    delete feature_group_url("christmas_hats", group)
    assert_not Feature.on?(:christmas_hats, users(:two))
  end

  test "a switch that has ended can't be turned on for a group" do
    group = Group.create!(name: "Testers")
    features(:christmas_hats).end_on(Date.new(2020, 1, 6))
    post feature_groups_url("christmas_hats"), params: { group_id: group.id }
    assert_equal "This switch has ended. Change its last day first.", flash[:alert]
    assert_empty features(:christmas_hats).groups
  end

  test "the page counts each chosen player once" do
    group = Group.create!(name: "Testers")
    group.add([ users(:one), users(:two) ])
    features(:christmas_hats).groups << group
    features(:christmas_hats).add([ users(:one) ])

    get features_url
    assert_select "##{dom_id(features(:christmas_hats))} a[href=?]", players_path(switch: "christmas_hats"), "2"
  end

  test "only admins get in, and only known switches exist" do
    patch feature_url("something_else"), params: { everyone: "true" }
    assert_response :not_found

    users(:one).update!(admin: false)
    get features_url
    assert_response :not_found
    patch feature_url("christmas_hats"), params: { everyone: "true" }
    assert_response :not_found
    group = Group.create!(name: "Testers")
    group.add([ users(:one) ])
    post feature_groups_url("christmas_hats"), params: { group_id: group.id }
    assert_response :not_found
    delete feature_group_url("christmas_hats", group)
    assert_response :not_found
    assert_not features(:christmas_hats).reload.on_for?(users(:one))
  end
end
