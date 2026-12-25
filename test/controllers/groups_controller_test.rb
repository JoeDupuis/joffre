require "test_helper"

class GroupsControllerTest < ActionDispatch::IntegrationTest
  setup do
    users(:one).update!(admin: true)
    sign_in_as(users(:one))
    @group = Group.create!(name: "Testers")
  end

  test "lists the groups with their players and switches" do
    @group.add([ users(:one), users(:two) ])
    Feature.named("bot_banter").groups << @group

    I18n.available_locales.each do |locale|
      users(:one).update!(locale:)
      get groups_url
      assert_select "#group_#{@group.id}" do
        assert_select "a[href=?]", players_path(group: @group.id), "2"
        assert_select ".chip", 1
      end
    end
  end

  test "a new group leads to the players to put in it" do
    post groups_url, params: { group: { name: "  Close   friends " } }
    group = Group.find_by!(name: "Close friends")
    assert_redirected_to players_path(to: "group-#{group.id}")
  end

  test "names are needed and unique" do
    [ " ", "TESTERS", "a" * 41 ].each do |name|
      assert_no_difference -> { Group.count } do
        post groups_url, params: { group: { name: } }
      end
      assert_redirected_to groups_path
      assert flash[:alert]
    end

    other = Group.create!(name: "Friends")
    patch group_url(other), params: { group: { name: "testers" } }
    assert flash[:alert]
    assert_equal "Friends", other.reload.name
    patch group_url(other), params: { group: { name: "Family" } }
    assert_equal "Family", other.reload.name
  end

  test "deleting a group keeps its players" do
    @group.add([ users(:two) ])
    assert_no_difference -> { User.count } do
      delete group_url(@group)
    end
    assert_not Group.exists?(@group.id)
    assert_empty GroupMembership.all
  end

  test "only admins get in" do
    users(:one).update!(admin: false)
    get groups_url
    assert_response :not_found
    post groups_url, params: { group: { name: "Mine" } }
    assert_response :not_found
    patch group_url(@group), params: { group: { name: "Mine" } }
    assert_response :not_found
    delete group_url(@group)
    assert_response :not_found
    assert_equal [ "Testers" ], Group.pluck(:name)
  end
end
