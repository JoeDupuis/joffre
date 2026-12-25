require "test_helper"

class PlayerSelectionsControllerTest < ActionDispatch::IntegrationTest
  setup do
    users(:one).update!(admin: true)
    sign_in_as(users(:one))
    @group = Group.create!(name: "Testers")
    @people = [ users(:one), users(:two) ]
  end

  test "players go in and out of a group together, and the list keeps its filters" do
    from_list = { "HTTP_REFERER" => players_url(group: "none") }
    post player_selection_url, params: { to: "group-#{@group.id}", user_ids: @people.map(&:id) }, headers: from_list
    assert_redirected_to players_url(group: "none")
    assert_equal @people.sort_by(&:id), @group.users.sort_by(&:id)
    assert_equal "2 players added to Testers.", flash[:notice]

    post player_selection_url, params: { to: "group-#{@group.id}", user_ids: @people.map(&:id) }
    assert_equal "They already had it: Testers.", flash[:notice]

    delete player_selection_url, params: { to: "group-#{@group.id}", user_ids: [ users(:two).id ] }
    assert_equal [ users(:one) ], @group.users.reload.to_a
    assert_equal "One player removed from Testers.", flash[:notice]
  end

  test "players get and lose a switch together, and the page says who keeps it through a group" do
    banter = Feature.named("bot_banter")
    banter.groups << @group
    @group.add([ users(:two) ])

    post player_selection_url, params: { to: "switch-bot_banter", user_ids: @people.map(&:id) }
    assert_equal 2, banter.users.count

    delete player_selection_url, params: { to: "switch-bot_banter", user_ids: @people.map(&:id) }
    assert_equal 0, banter.users.count
    assert_equal "One player still has it through a group.", flash[:alert]
    assert banter.on_for?(users(:two))
    assert_not banter.on_for?(users(:one))
  end

  test "a switch that has ended takes nobody" do
    Feature.named("bot_banter").end_on(Date.new(2020, 1, 6))
    post player_selection_url, params: { to: "switch-bot_banter", user_ids: @people.map(&:id) }
    assert_equal "This switch has ended. Change its last day first.", flash[:alert]
    assert_empty Feature.named("bot_banter").users
  end

  test "bots, no players or no choice change nothing" do
    bot = User.create!(name: "Robot", bot: true, email_address: "robot@bots.invalid", password: "password")
    [
      { to: "group-#{@group.id}", user_ids: [ bot.id ] },
      { to: "group-#{@group.id}" },
      { to: "group-0", user_ids: [ users(:two).id ] },
      { to: "", user_ids: [ users(:two).id ] },
      { user_ids: [ users(:two).id ] }
    ].each do |params|
      post(player_selection_url, params:)
      assert_redirected_to players_path
      assert flash[:alert]
    end
    assert_empty GroupMembership.all

    post player_selection_url, params: { to: "switch-nothing", user_ids: [ users(:two).id ] }
    assert_response :not_found
  end

  test "only admins can" do
    users(:one).update!(admin: false)
    post player_selection_url, params: { to: "group-#{@group.id}", user_ids: @people.map(&:id) }
    assert_response :not_found
    @group.add(@people)
    delete player_selection_url, params: { to: "group-#{@group.id}", user_ids: @people.map(&:id) }
    assert_response :not_found
    assert_equal 2, @group.users.count
  end
end
