require "test_helper"

class PublicSeatsControllerTest < ActionDispatch::IntegrationTest
  setup { sign_in_as(users(:one)) }

  test "the public game screen stays connected to the news of the tables while it refreshes" do
    sign_in_as(users(:stranger_one))
    get new_public_seat_url

    assert_select "meta[name='turbo-refresh-method'][content='morph']"
    assert_select "turbo-cable-stream-source[data-controller='live-refresh']"
  end

  test "home only has a button that leads to the public game screen" do
    get root_path
    assert_select ".way-in", count: 0
    assert_select ".home-nav a.-secondary[href=?]", new_public_seat_path, text: "Public Game"
  end

  test "the public game screen says when nobody waits and counts those who do" do
    get new_public_seat_path
    assert_select ".way-in", count: 1
    assert_select "#way-in .count", text: "Nobody is waiting right now. You can start with bots."
    assert_select "#way-in button", text: "Open a table"

    Matchmaking.new.seat!(users(:two))
    get new_public_seat_path
    assert_select "#way-in .count.-on", text: "1 person is waiting"
    assert_select "#way-in button", text: "Sit down"
    assert_select "#way-in .rules", text: /10 minutes per turn/
  end

  test "sitting down leads to the waiting table" do
    post public_seats_path
    follow_redirect!

    assert_response :success
    assert_select "h1", text: "Public Game"
    assert_select ".seat-row", count: 4
    assert_select ".seat-row.-free", count: 3
    assert_select ".write", count: 0
    assert_select ".voice-box", count: 0
    assert_select ".phrases button", text: "Hello!"
    get new_public_seat_path
    assert_select "#way-in a", text: "Back to my table"
  end

  test "a public game goes by the people in it, never by the name of the button that starts one" do
    game = Matchmaking.new.seat!(users(:one))
    get games_path
    assert_select ".game-item .title", text: "Your table"

    Matchmaking.new.seat!(users(:two))
    get games_path
    assert_select ".game-item:has(a[href='#{game_path(game)}'])" do
      assert_select ".title", text: "With User Two"
      assert_select ".with", count: 0
    end

    game.reload.propose_bots!(users(:one))
    game.agree_to_bots!(users(:two))
    last_bidder = game.reload.ordered_players(game.players.find_by(user: users(:one))).last
    game.players.update_all([ "dealer = (id = ?)", last_bidder.id ])
    get root_path
    assert_select "a.up-next-game[href=?]", game_path(game), count: 1 do
      assert_select ".name", text: /\AWith .*User Two/
      assert_select ".continue", text: "Continue"
    end
    assert_select ".up-next-game", text: /Public Game/, count: 0

    get game_path(game)
    assert_select "#menu-title", text: /\AWith .*User Two/
  end

  test "a page from before the two kinds became one still finds a seat" do
    post public_seats_path, params: { pace: "slow" }
    assert_redirected_to users(:one).public_game
    assert_predicate users(:one).public_game, :relaxed?
  end

  test "friends' games keep their own choices of time" do
    get new_game_path
    assert_equal %w[unlimited quick slow], css_select("select[name='game[turn_limit]'] option").map { |option| option[:value] }
  end

  test "asking, answering and giving up a seat" do
    table = Matchmaking.new.seat!(users(:two))
    post public_seats_path
    assert_redirected_to table
    table.reload.propose_bots!(users(:two))

    get game_path(table)
    assert_select "#waiting-card .title", text: "User Two wants to start now with bots"
    patch game_bot_proposal_path(table), params: { agreed: false }
    other = users(:one).public_game
    assert_redirected_to other
    assert_not_equal table, other

    get game_path(table)
    assert_redirected_to other
    delete games_player_path(other.players.sole)
    assert_redirected_to root_path
    assert_not Game.exists?(other.id)
  end

  test "a seat given up during the game is not offered again" do
    post public_seats_path
    game = users(:one).public_game
    post game_bot_proposal_path(game)
    get game_path(game)
    assert_select ".overlay-button.-danger", text: "Give up my seat"
    assert_select ".stuck", count: 0
    Matchmaking.new.tap { |matchmaking| game.players.find_by(user: users(:one)).seen!; matchmaking.seat!(users(:two)) }
    game.players.find_by(user: users(:two)).seen!

    delete games_player_path(game.players.find_by(user: users(:one)))
    post public_seats_path

    assert_not_includes game.reload.users, users(:one)
    assert_not_nil users(:one).public_game
  end

  test "nobody else can give up your seat or answer for your table" do
    table = Matchmaking.new.seat!(users(:two))

    delete games_player_path(table.players.sole)
    assert_response :not_found
    post game_bot_proposal_path(table)
    assert_response :not_found
    get game_call_path(table)
    assert_response :not_found
    get join_game_path(table.game_code)
    assert_select ".waiting-table", count: 0
  end

  test "a finished public game offers another one" do
    post public_seats_path
    game = users(:one).public_game
    post game_bot_proposal_path(game)
    game.reload.update_columns(status: Game.statuses[:done])

    get game_path(game)
    assert_select "form[action=?] button", public_seats_path, text: "Play again"
    assert_select "form[action=?]", game_rematch_path(game), count: 0
  end

  test "every state of the waiting table reads in French" do
    users(:one).update!(locale: "fr")
    table = Matchmaking.new.seat!(users(:two))
    post public_seats_path
    table.reload.propose_bots!(users(:two))
    get game_path(table)
    assert_select "#waiting-card .title", text: "User Two veut commencer maintenant avec des bots"
    patch game_bot_proposal_path(table), params: { agreed: true }
    get new_public_seat_path
    assert_select "h1", text: "Partie publique"
    assert_select "#way-in .rules", text: /10 minutes par tour/
  end
end
