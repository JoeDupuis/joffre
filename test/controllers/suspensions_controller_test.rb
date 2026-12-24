require "test_helper"

class SuspensionsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @admin = users(:one)
    @admin.update!(admin: true)
    @person = users(:two)
    @report = PlayerReport.create!(reporter: @admin, reported: @person, reason: :messages)
    sign_in_as(@admin)
  end

  test "an admin suspends an account from a report and lifts it" do
    game = games(:playing_game)
    seat = game.players.find_by!(user: @person)

    get player_reports_url
    assert_select "form[action='#{suspensions_path}'] button", "Suspend account"
    post suspensions_url, params: { user_id: @person.id }

    assert_redirected_to player_reports_path
    assert @person.reload.suspended?
    assert @report.reload.handled_at
    assert seat.reload.user.bot?
    follow_redirect!
    assert_select ".status-badge", "Suspended"
    assert_select "h2", "Suspended accounts"

    delete suspension_url(@person)
    assert_not @person.reload.suspended?
  end

  test "a finished game keeps its player, who isn't brought into the rematch" do
    game = games(:playing_game)
    game.update_columns(status: Game.statuses[:done])

    Suspension.new(@person).start

    assert game.users.exists?(@person.id)
    assert_not game.reload.rematch!(@admin).users.exists?(@person.id)
  end

  test "a game with only bots waits for the suspension to be lifted" do
    game = Game.create!(name: "Alone")
    game.players.create!(user: @person, owner: true, dealer: true)
    game.seat_bots!(3)
    game.update!(status: :bidding)

    Suspension.new(@person).start

    assert game.users.exists?(@person.id)
  end

  test "a table waiting for players doesn't keep a suspended host" do
    game = Game.create!(name: "Open")
    game.players.create!(user: @person, owner: true, dealer: true)

    Suspension.new(@person).start

    assert_not Game.exists?(game.id)
  end

  test "only admins suspend, and never another admin" do
    @person.update!(admin: true)
    post suspensions_url, params: { user_id: @person.id }
    assert_not @person.reload.suspended?

    @admin.update!(admin: false)
    @person.update!(admin: false)
    post suspensions_url, params: { user_id: @person.id }
    assert_response :not_found
    assert_not @person.reload.suspended?
  end

  test "a suspended player only reaches the way out" do
    Suspension.new(@person).start
    sign_in_as(@person)

    [ root_url, games_url, friendships_url, settings_url, new_game_url ].each do |url|
      get url
      assert_redirected_to suspended_account_path
    end
    assert_no_difference("Game.count") { post games_url, params: { game: { name: "New" } } }
    assert_redirected_to suspended_account_path

    get suspended_account_url
    assert_select "h1", "Your account is suspended"
    assert_select ".masthead .links", 0
    get new_problem_url
    assert_response :success
    get new_account_deletion_url
    assert_response :success
    delete session_url
    assert_redirected_to new_session_path
  end

  test "a suspended player can still delete the account" do
    Suspension.new(@person).start
    sign_in_as(@person)

    post account_deletion_url, params: { password: "password" }

    assert_not User.exists?(@person.id)
  end

  test "the page is only for suspended players" do
    get suspended_account_url
    assert_redirected_to root_path
  end

  test "nobody can find or invite a suspended player" do
    Suspension.new(@person).start

    assert_empty User.by_email_or_code(@person.email_address)
    assert_not_includes @admin.all_friends, @person
    assert_not_includes @admin.played_with, @person
  end
end
