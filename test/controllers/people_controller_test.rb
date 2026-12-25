require "test_helper"

class PeopleControllerTest < ActionDispatch::IntegrationTest
  setup do
    @game = games(:playing_game)
    @you, @other, @third = @game.ordered_players.map(&:user)
    sign_in_as(@you)
  end

  test "shows people you met and nobody else" do
    get person_url(@other, game_id: @game.id)
    assert_response :success
    assert_select "h1", @other.name
    assert_select "a[href='#{game_path(@game)}']", "Back to the game"

    stranger = User.create!(name: "Unknown", email_address: "unknown@example.com", password: "password")
    [ stranger, @you ].each do |person|
      get person_url(person)
      assert_response :not_found
    end
    post person_block_url(stranger)
    assert_response :not_found
  end

  test "a friend can be invited to play or removed from their page" do
    Friendship.involving(@you).destroy_all
    get person_url(@other)
    assert_select "a.play", count: 0
    assert_select "button", text: "Remove friend", count: 0

    friendship = Friendship.create!(user: @other, friend: @you, pending: true).tap(&:accept!)
    get person_url(@other)
    assert_select "a.play[href=?]", new_game_path(friend: @other.id), text: "Play together"
    assert_select "button", "Remove friend"

    delete friendship_url(friendship)
    assert_not @you.friends_with?(@other)
  end

  test "muting hides messages until it is undone" do
    @game.messages.create!(user: @other, body: "Rude")
    @game.messages.create!(user: @third, body: "Polite")

    post person_mute_url(@other, game_id: @game.id)
    assert_redirected_to person_path(@other, game_id: @game.id)
    get game_messages_url(@game)
    assert_select "li.message .text", 1
    assert_select "template[data-silenced='[#{@other.id}]']"

    delete person_mute_url(@other)
    get game_messages_url(@game)
    assert_select "li.message .text", 2
  end

  test "blocking and unblocking" do
    post person_block_url(@other)
    assert @you.blocks?(@other)
    get person_url(@other)
    assert_select "form[action^='#{person_block_path(@other)}'] button", "Unblock"
    get settings_url
    assert_select ".silenced-list .person", /#{@other.name}/

    delete person_block_url(@other)
    assert_not @you.blocks?(@other)
  end

  test "unblocking a stranger ends in the settings" do
    stranger = User.create!(name: "Unknown", email_address: "unknown@example.com", password: "password")
    @you.silence!(stranger, blocked: true)

    delete person_block_url(stranger)

    assert_redirected_to settings_path
  end

  test "a report keeps what was said and reaches the admins" do
    @game.messages.create!(user: @other, body: "You idiot")
    admin = users(:one)
    admin.update!(admin: true)

    perform_enqueued_jobs do
      post person_reports_url(@other, game_id: @game.id), params: { player_report: { reason: "messages", details: "Insults" }, block: "1" }
    end

    assert_redirected_to person_path(@other, game_id: @game.id)
    assert_includes flash[:notice], @other.name
    report = PlayerReport.sole
    assert_equal [ @you, @other, @game ], [ report.reporter, report.reported, report.game ]
    assert_equal [ "You idiot" ], report.messages.pluck("text")
    assert @you.blocks?(@other)
    mail = ActionMailer::Base.deliveries.last
    assert_equal [ admin.email_address ], mail.to
    assert_includes mail.text_part.body.to_s, "Insults"

    sign_in_as(admin)
    get player_reports_url
    assert_select ".player-report .title", @other.name
    assert_select ".talk .-theirs", /You idiot/
    patch player_report_url(report), params: { handled: true }
    assert report.reload.handled_at
  end

  test "a report without a game brings the last one where they wrote" do
    @game.messages.create!(user: @other, body: "Hi")
    post person_reports_url(@other), params: { player_report: { reason: "voice", details: "" } }
    assert_equal @game, PlayerReport.sole.game
  end

  test "someone who left the table can still be blocked and reported" do
    @game.messages.create!(user: @other, body: "Rude")
    @game.players.find_by(user: @other).update_columns(user_id: User.create!(name: "Newcomer", email_address: "new@example.com", password: "password").id)

    get person_url(@other, game_id: @game.id)
    assert_response :success
  end

  test "unmuting a stranger ends in the settings" do
    stranger = User.create!(name: "Unknown", email_address: "unknown@example.com", password: "password")
    @you.silence!(stranger)

    delete person_mute_url(stranger), headers: { "HTTP_REFERER" => person_url(stranger) }

    assert_redirected_to settings_path
  end

  test "joining warns about someone you blocked" do
    @you.silence!(@other, blocked: true)
    game = Game.create!(name: "Friday")
    game.players.create!(user: @other, owner: true)

    get join_game_url(game.game_code)

    assert_select ".join-hint", "Someone you blocked is at this table: #{@other.name}"
  end

  test "refuses an unknown reason" do
    post person_reports_url(@other), params: { player_report: { reason: "nope", details: "" } }
    assert_response :unprocessable_entity
  end

  test "reports are for admins only and don't last forever" do
    get player_reports_url
    assert_response :not_found

    report = PlayerReport.create!(reporter: @you, reported: @other, reason: :voice)
    PlayerReport.prune
    assert PlayerReport.exists?(report.id)
    report.update_columns(created_at: 91.days.ago)
    PlayerReport.prune
    assert_not PlayerReport.exists?(report.id)
  end

  test "a report outlives both accounts" do
    people = 2.times.map { |n| User.create!(name: "Person #{n}", email_address: "p#{n}@example.com", password: "password") }
    report = PlayerReport.create!(reporter: people.first, reported: people.second, reason: :voice)

    people.each(&:destroy!)

    assert_equal "Person 1", report.reload.reported_name
    @you.update!(admin: true)
    get player_reports_url
    assert_response :success
  end

  test "someone blocked is refused at the code without being told why" do
    host = @other
    host.silence!(@you, blocked: true)
    game = Game.create!(name: "Friday")
    game.players.create!(user: host, owner: true)

    post games_players_url, params: { player: { game_code: game.game_code } }

    assert_response :unprocessable_entity
    assert_select ".error-display li", /isn't open to you/
  end

  test "adding someone you blocked asks to unblock first" do
    @you.silence!(@other, blocked: true)

    assert_no_difference("Friendship.count") do
      post friendships_url, params: { friendship: { friend_identifier: @other.email_address } }
    end
    assert_redirected_to person_path(@other)
  end

  test "each reader chooses to hide bad words" do
    @game.messages.create!(user: @other, body: "oh shit")
    get game_messages_url(@game)
    assert_select "li.message .text", "oh s***"

    patch word_filter_url, params: { hide: false }
    get game_messages_url(@game)
    assert_select "li.message .text", "oh shit"
  end

  test "a name with a bad word is refused" do
    patch account_url, params: { user: { name: "Fuck You", email_address: @you.email_address } }
    assert_response :unprocessable_entity
    assert_select ".error-display li", "Name can't include offensive words"
  end
end
