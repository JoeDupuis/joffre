require "test_helper"

class GamesControllerTest < ActionDispatch::IntegrationTest
  def setup
    @user = users(:one)
    sign_in_as(@user)
  end

  test "should get new when authenticated" do
    get new_game_url
    assert_response :success
  end

  test "should redirect to login when not authenticated" do
    sign_out
    get new_game_url
    assert_redirected_to new_session_path(back: new_game_path)
  end

  test "should get index" do
    get games_url
    assert_response :success
  end

  test "should create game with valid params" do
    assert_difference("Game.count") do
      assert_difference("Player.count") do
        post games_url, params: { game: { name: "My Test Game" } }
      end
    end

    game = Game.last
    assert_redirected_to game_path(game)
    assert flash[:notice].present?
    assert_equal "My Test Game", game.name
    assert_equal @user, game.owner
    assert game.players.find_by(user: @user).owner?
  end

  test "a game started with a friend invites them" do
    friendships(:one).accept!
    get new_game_url(friend: users(:two).id)
    assert_select ".playing-with strong", users(:two).name

    post games_url, params: { friend: users(:two).id, game: { name: "" } }
    assert_select "input[name=friend][value='#{users(:two).id}']"

    assert_enqueued_with(job: InvitationNotificationJob) do
      post games_url, params: { friend: users(:two).id, game: { name: "Us" } }
    end
    assert_equal "Game created. #{users(:two).name} was invited.", flash[:notice]
    assert_equal users(:two), Game.last.invitations.sole.user
  end

  test "someone who is not a friend is not invited to a new game" do
    get new_game_url(friend: users(:stranger_two).id)
    assert_select ".playing-with", count: 0

    assert_no_difference("Invitation.count") do
      post games_url, params: { friend: users(:stranger_two).id, game: { name: "Us" } }
    end
    assert_equal "Game created.", flash[:notice]
  end

  test "should not create game with invalid params" do
    assert_no_difference("Game.count") do
      post games_url, params: { game: { name: "" } }
    end

    assert_response :unprocessable_entity
  end

  test "owner should delete game" do
    game = games(:one)

    assert_difference("Game.count", -1) do
      delete game_url(game)
    end

    assert_redirected_to games_url
  end

  test "non owner cannot delete game" do
    sign_in_as(users(:two))
    game = games(:one)

    assert_no_difference("Game.count") do
      delete game_url(game)
    end

    assert_response :not_found
  end

  test "owner can start full game" do
    game = games(:full_game)
    sign_in_as(game.owner)

    assert_difference("Card.count", 32) do
      patch game_url(game), params: { game: { status: :bidding } }
    end

    assert_redirected_to game_url(game)
    game.reload
    assert game.bidding?
    assert_equal 32, game.cards.count
    assert_equal 8, game.players.first.cards.count
  end

  test "cannot start non full game" do
    game = games(:one)

    patch game_url(game), params: { game: { status: :bidding } }

    assert_redirected_to game_url(game)
    assert_match "2 on each team", flash[:alert]
    assert_predicate game.reload, :pending?
  end

  test "uneven teams explain why the game cannot start" do
    game = games(:full_game)
    players(:full_game_player_two).update!(team: 2)
    sign_in_as(game.owner)

    get game_url(game)
    assert_select "button[disabled]", text: "Start Game"
    assert_select ".start-hint"

    patch game_url(game), params: { game: { status: :bidding } }
    assert_match "2 on each team", flash[:alert]
    assert_predicate game.reload, :pending?
  end

  test "the result shows the final trick" do
    game = games(:playing_game)
    game.update!(max_score: 1)
    32.times { game.reload.play_card!(game.active_player.playable_cards.first) }
    assert_predicate game.reload, :done?
    sign_in_as(game.owner)

    catch_up(game)
    get game_url(game)

    assert_select "#game-over .final-trick .playing-card", 4
    assert_select "#game-over .final-trick .-winner", 1
  end

  test "owner cannot delete a game that has started" do
    %i[ bidding_game playing_game ].each do |name|
      game = games(name)
      sign_in_as(game.owner)

      assert_no_difference("Game.count") { delete game_url(game) }

      assert_redirected_to game_url(game)
      assert_equal I18n.t("games.destroy.failure"), flash[:alert]
    end
  end

  test "owner can delete a pending game" do
    sign_in_as(games(:one).owner)

    assert_difference("Game.count", -1) { delete game_url(games(:one)) }

    assert_redirected_to games_url
  end

  test "non owner cannot delete a game in progress" do
    sign_in_as(users(:two))
    game = games(:playing_game)

    assert_no_difference("Game.count") do
      delete game_url(game)
    end

    assert_response :not_found
  end

  test "player can view their own game" do
    game = games(:one)

    get game_url(game)

    assert_response :success
  end

  test "non-player is sent to the games list when viewing a game they are not in" do
    sign_in_as(users(:no_friends))
    game = games(:one)

    get game_url(game)

    assert_redirected_to games_url
    follow_redirect!
    assert_select ".flash-alert", text: "You're not a player in that game, or it was deleted."
  end

  test "non-player gets the same message for an existing game and a missing one" do
    sign_in_as(users(:no_friends))

    get game_url(games(:one))
    existing_alert = flash[:alert]
    get game_url(id: Game.maximum(:id) + 1)

    assert_redirected_to games_url
    assert_equal existing_alert, flash[:alert]
  end

  test "kicked player is sent to the games list" do
    game = games(:one)
    player = game.players.find_by!(owner: false)
    sign_in_as(player.user)
    player.destroy!

    get game_url(game)

    assert_redirected_to games_url
    follow_redirect!
    assert_select ".flash-alert", text: "You're not a player in that game, or it was deleted."
  end

  test "player is sent to the games list when the game was deleted" do
    game = games(:playing_game)
    game.destroy!

    get game_url(game)

    assert_redirected_to games_url
    follow_redirect!
    assert_select ".flash-alert", text: "You're not a player in that game, or it was deleted."
  end

  test "French-speaking non-player sees the access message in French" do
    users(:no_friends).update!(locale: "fr")
    sign_in_as(users(:no_friends))

    get game_url(games(:one))

    assert_redirected_to games_url
    follow_redirect!
    assert_select ".flash-alert", text: "Vous ne jouez pas dans cette partie, ou elle a été supprimée."
  end

  test "the table has no delete option" do
    game = games(:playing_game)
    sign_in_as(game.owner)

    get game_url(game)

    assert_select ".overlay.-menu"
    assert_select "form[action='#{game_path(game)}'] input[name='_method'][value='delete']", 0
  end

  test "non owner does not see a delete option in game" do
    sign_in_as(users(:two))

    get game_url(games(:playing_game))

    assert_select ".overlay.-menu a[href='#{games_path}']"
    assert_select ".overlay.-menu form[action='#{game_path(games(:playing_game))}']", 0
  end

  test "should create game with custom settings" do
    post games_url, params: { game: { name: "Tournament", minimum_bid: 7, max_score: 40 } }

    game = Game.last
    assert_redirected_to game_path(game)
    assert_equal 7, game.minimum_bid
    assert_equal 40, game.max_score
  end

  test "should create game with default settings" do
    post games_url, params: { game: { name: "Defaults" } }

    game = Game.last
    assert_equal 6, game.minimum_bid
    assert_equal 41, game.max_score
  end

  test "should not create game with invalid settings" do
    assert_no_difference("Game.count") do
      post games_url, params: { game: { name: "Bad", minimum_bid: 8, max_score: 0 } }
    end

    assert_response :unprocessable_entity
    assert_select "details.rule-fold[open]"
  end

  test "should keep the rules folded when only the name is wrong" do
    post games_url, params: { game: { name: "", max_score: 41 } }

    assert_response :unprocessable_entity
    assert_select "details.rule-fold:not([open])"
  end

  test "new game form includes settings" do
    get new_game_url

    assert_select "select[name='game[minimum_bid]'] option", count: 3
    assert_select "details.rule-fold:not([open]) input[name='game[max_score]'][value='41']"
    assert_select "input[name='game[name]'][value='User One’s table']"
    assert_select ".rule-summary .stat", text: /Starting bid 6/
    assert_select ".rule-summary .stat", text: /Target score 41/
    assert_select ".rule-summary .stat", text: /Time per turn No limit/
    assert_select ".rule-summary .extras > span:not([hidden])", 0
  end

  test "lobby shows game settings" do
    game = games(:one)
    game.update!(minimum_bid: 7, max_score: 40)

    get game_url(game)

    assert_select ".game-settings .item", text: /Starting bid\s*7/
    assert_select ".game-settings .item", text: /Target score\s*40/
  end

  test "owner cannot finish a pending game" do
    game = games(:full_game)
    sign_in_as(game.owner)

    patch game_url(game), params: { game: { status: :done } }

    assert_response :unprocessable_entity
    assert game.reload.pending?
  end

  test "owner cannot finish a game in progress" do
    game = games(:playing_game)
    sign_in_as(game.owner)

    patch game_url(game), params: { game: { status: :done } }

    assert_response :unprocessable_entity
    assert game.reload.playing?
  end

  test "owner cannot move a game in progress back to bidding" do
    game = games(:playing_game)
    sign_in_as(game.owner)

    patch game_url(game), params: { game: { status: :bidding } }

    assert_response :unprocessable_entity
    assert game.reload.playing?
  end

  test "owner cannot reset a started game to pending" do
    game = games(:bidding_game)
    sign_in_as(game.owner)

    patch game_url(game), params: { game: { status: :pending } }

    assert_response :unprocessable_entity
    assert game.reload.bidding?
  end

  test "owner cannot update game settings through update" do
    game = games(:full_game)
    sign_in_as(game.owner)

    patch game_url(game), params: { game: { status: :bidding, max_score: 1 } }

    assert_redirected_to game_url(game)
    assert_equal 41, game.reload.max_score
  end

  test "non owner cannot start game" do
    game = games(:full_game)
    sign_in_as(users(:two))

    patch game_url(game), params: { game: { status: :bidding } }

    assert_response :not_found
    assert game.reload.pending?
  end

  test "owner cannot delete a finished game" do
    game = games(:playing_game)
    game.update_column(:status, Game.statuses[:done])
    sign_in_as(game.owner)

    assert_no_difference("Game.count") { delete game_url(game) }

    assert_redirected_to game_url(game)
  end

  test "non owner cannot delete finished game" do
    game = games(:playing_game)
    game.update_column(:status, Game.statuses[:done])
    sign_in_as(users(:two))

    assert_no_difference("Game.count") do
      delete game_url(game)
    end

    assert_response :not_found
  end

  test "index shows status of each game" do
    finished = games(:playing_game)
    finished.update_column(:status, Game.statuses[:done])
    finished.round_scores.create!(number: 1, team: 1, score: 42)
    finished.round_scores.create!(number: 1, team: 2, score: 12)

    get games_url(finished: 20)

    assert_select ".game-item", text: /Game One.*Waiting for players \(2\/4\)/m
    assert_select "#game_#{games(:bidding_game).id}" do
      assert_select ".title", "Bidding Game"
      assert_select ".game-status", "Bidding"
      assert_select ".side .value", text: "0", count: 2
      assert_select ".deal", "Hand 1"
      assert_select ".code", 0
    end
    assert_select "#game_#{finished.id}" do
      assert_select ".title", "Playing Game"
      assert_select ".game-status", "You won"
      assert_select ".-us .value", "42"
      assert_select ".-them .value", "12"
    end
  end

  test "index offers delete for pending games and removal for finished ones" do
    games(:playing_game).update_column(:status, Game.statuses[:done])

    get games_url(finished: 20)

    assert_select "form[action='#{game_path(games(:one))}'] button[data-turbo-confirm]", text: "Delete"
    assert_select "form[action='#{game_hiding_path(games(:playing_game))}'] button", text: "Remove from my list"
    assert_select "form[action='#{game_path(games(:bidding_game))}']", 0
  end

  test "finished games stay in a closed section at the bottom" do
    game = games(:playing_game)
    game.update_column(:status, Game.statuses[:done])

    get games_url

    assert_select ".game-item .title", text: game.name, count: 0
    assert_select ".finished-games .toggle[aria-expanded=false][href=?]", games_path(finished: 20), text: "Finished games (1)"

    get games_url(finished: 20)

    assert_select ".finished-games .game-item .title", text: game.name, count: 1
    assert_select ".finished-games .toggle[aria-expanded=true][href=?]", games_path
    assert_select ".finished-games input[name=finished][value='20']"
  end

  test "there is no finished section without finished games" do
    get games_url

    assert_select ".finished-games", 0
  end

  test "finished games come a page at a time, latest first" do
    user = User.create!(name: "Collector", email_address: "collector@joffre.test", password: "password")
    25.times do |number|
      game = Game.create!(name: "Old #{number}", players: [ Player.new(user:, owner: true, dealer: true) ])
      game.update_columns(status: Game.statuses[:ended], updated_at: number.days.ago)
    end
    sign_in_as(user)

    get games_url
    assert_select ".game-item", 0
    assert_select "p", text: "You have no games going right now."

    get games_url(finished: 20)
    assert_select ".finished-games .game-item", 20
    assert_select ".finished-games .game-item:first-child .title", text: "Old 0"
    assert_select ".finished-games a[href=?]", games_path(finished: 40), text: "Show more"

    get games_url(finished: 40)
    assert_select ".finished-games .game-item", 25
    assert_select ".finished-games a", text: "Show more", count: 0

    get games_url(finished: "-3")
    assert_select ".game-item", 0

    get games_url(finished: { a: 1 })
    assert_select ".game-item", 0
  end

  test "the closed section tells how many messages are unread in it" do
    game = games(:playing_game)
    game.update_column(:status, Game.statuses[:done])
    author = game.players.where.not(user: users(:two)).first.user
    game.messages.create!(user: author, body: "Good game")
    sign_in_as(users(:two))

    get games_url

    assert_select ".finished-games .toggle .unread", text: /1/
  end

  test "index and dashboard refresh when games change" do
    get games_url
    assert_select "turbo-cable-stream-source", minimum: 2

    get root_url
    assert_select "turbo-cable-stream-source", minimum: 2
  end

  test "new game form starts with the rules used last time" do
    post games_url, params: { game: { name: "House", minimum_bid: 5, max_score: 52, insult_penalty: "1", dealer_can_match: "1", bidder_wins_double_finish: "0", hide_last_trick: "1", all_players_pass_strategy: "move_dealer" } }

    get new_game_url

    assert_select "details.rule-fold:not([open]) .rule-summary" do
      assert_select ".stat", text: /Starting bid 5/
      assert_select ".stat", text: /Target score 52/
      assert_select "[data-strategy=move_dealer]:not([hidden])"
      assert_select ".extras > span:not([hidden])", 3
      assert_select "[data-rule=bidder_wins_double_finish][hidden]"
    end
    assert_select "select[name='game[minimum_bid]'] option[selected]", text: "5"
    assert_select "input[name='game[max_score]'][value='52']"
    assert_select "input[type=checkbox][name='game[insult_penalty]'][checked]"
    assert_select "input[type=checkbox][name='game[dealer_can_match]'][checked]"
    assert_select "input[type=checkbox][name='game[hide_last_trick]'][checked]"
    assert_select "input[type=checkbox][name='game[bidder_wins_double_finish]'][checked]", 0
    assert_select "input[name='game[name]'][value='House']", 0
  end

  test "lobby shows the house rules and the full rules" do
    games(:one).update!(insult_penalty: true, dealer_can_match: true, hide_last_trick: true)

    get game_url(games(:one))

    assert_select ".item .value", text: "Insult, Dealer can match, Hide the previous trick"
    assert_select ".rules-panel .rules", text: /loses 5 points/
    assert_select ".rules-panel .rules", text: /by matching the high bid/
    assert_select ".rules-panel .rules", text: /nobody can look at it again/
  end

  test "index only lets non owners quit pending games" do
    sign_in_as(users(:two))

    get games_url

    assert_select ".game-item", text: /Game One.*Give up my seat/m
    assert_select ".game-item", text: /Playing Game/ do |items|
      assert_select items.first, "form", 0
    end
  end

  test "index shows negative scores with a minus sign" do
    finished = games(:playing_game)
    finished.update_column(:status, Game.statuses[:done])
    finished.round_scores.create!(number: 1, team: 1, score: -18)
    finished.round_scores.create!(number: 1, team: 2, score: 48)

    get games_url(finished: 20)

    assert_select "#game_#{finished.id}" do
      assert_select ".game-status", "Opponents won"
      assert_select ".-us .value", "−18"
      assert_select ".-them .value", "48"
    end
  end

  test "the list follows the double finish rule when the winning team has fewer points" do
    game = games(:playing_game)
    game.update!(status: :done, max_score: 9, bidder_wins_double_finish: true)
    us = players(:playing_game_player_one)
    them = players(:playing_game_player_two)
    [ [ 3, 7, them ], [ 6, 4, us ] ].each_with_index do |(ours, theirs, bidder), index|
      [ ours, theirs ].each_with_index do |points, side|
        game.round_scores.create!(number: index + 1, team: side + 1, score: points, points_taken: points, bidder:, bid_amount: 6)
      end
    end

    get games_url(finished: 20)
    assert_select "#game_#{game.id}" do
      assert_select ".game-status", "You won"
      assert_select ".-us .value", "9"
      assert_select ".-them .value", "11"
    end

    sign_in_as(them.user)
    get games_url(finished: 20)
    assert_select "#game_#{game.id}" do
      assert_select ".game-status", "Opponents won"
      assert_select ".-us .value", "11"
      assert_select ".-them .value", "9"
    end
  end

  test "should show the end screen to the winning team of a done game" do
    game = games(:playing_game)
    game.update!(status: :done)
    game.round_scores.create!(number: 1, team: 1, score: 48)
    game.round_scores.create!(number: 1, team: 2, score: -18)

    get game_url(game)

    assert_response :success
    assert_select ".overlay.-game-over .title", text: "Your team wins"
    assert_select ".overlay.-game-over .sum th", text: "Final score"
    assert_select ".overlay.-game-over .column.-us .points", text: "48"
    assert_select ".overlay.-game-over .column.-them .points", text: "−18"
    assert_select ".overlay.-game-over .column.-us.-win .delta.-up", text: "+66"
    assert_select ".overlay.-game-over a.overlay-button[href=?]", games_path
    assert_select ".overlay.-menu", 0
  end

  test "should show the end screen to the losing team when both teams crossed max_score" do
    sign_in_as(users(:two))
    game = games(:playing_game)
    game.update!(status: :done)
    game.round_scores.create!(number: 1, team: 1, score: 48)
    game.round_scores.create!(number: 1, team: 2, score: 45)

    get game_url(game)

    assert_response :success
    assert_select ".overlay.-game-over .title", text: "Opponents win"
    assert_select ".overlay.-game-over .column.-us .delta.-down", text: "−3"
    assert_select ".overlay.-game-over .column.-them.-win"
  end

  test "shows the last completed trick with its winner until the next card is led" do
    game = games(:playing_game)

    4.times do
      player = game.reload.active_player
      game.play_card!(player.playable_cards.first)
    end
    trick = game.last_completed_trick

    catch_up(game)
    get game_url(game)

    assert_response :success
    assert_select ".trick.-last > .slot.-filled .playing-card", 4
    assert_select ".trick > .slot.-winner", 1
    assert_select ".trick > .slot.-winner .points", text: "+#{trick.value}"
    assert_select ".won-flash .tag", text: /take/
    assert_select ".trick[data-taken-by] > .tag", text: /Trick\s*2 \/ 8/
    assert_select ".previous-trick.-uncollected", 1
  end

  test "only the winner of a trick can pick it up, and the points wait for it" do
    game = games(:playing_game)
    4.times { game.play_card!(game.reload.active_player.playable_cards.first) }
    trick = game.last_completed_trick
    catch_up(game)

    game.players.each do |player|
      sign_in_as(player.user)
      get game_url(game)

      side = player.team == trick.winner.team ? "us" : "them"
      assert_select ".trick[data-taken-by='#{side}']", 1
      assert_select ".trick > button.collect", player == trick.winner ? 1 : 0
      assert_select ".score-pill .team.-#{side} .round.-before", text: "0"
      assert_select ".score-pill .team.-#{side} .round:not(.-before)", text: "+#{trick.value}"
    end
  end

  test "showing the game between tricks does not create or modify tricks" do
    game = games(:playing_game)

    4.times do
      player = game.reload.active_player
      game.play_card!(player.playable_cards.first)
    end
    catch_up(game)
    before = game.tricks.order(:id).map(&:attributes)

    assert_no_difference "Trick.count" do
      game.players.each do |player|
        sign_in_as(player.user)
        get game_url(game)
        assert_response :success
        assert_select ".trick.-last > .slot.-filled", 4
      end
    end
    assert_equal before, game.tricks.order(:id).map(&:attributes)
  end

  test "a hidden last trick is nowhere on the page once it is picked up" do
    game = games(:playing_game)
    game.update!(hide_last_trick: true)
    4.times { game.play_card!(game.reload.active_player.playable_cards.first) }
    catch_up(game)

    get game_url(game)
    assert_select ".trick.-last > .slot.-filled", 4
    assert_select ".previous-trick, dialog.table-note", 0

    game.players.update_all(cleared_move: game.moves.maximum(:number))
    get game_url(game)
    assert_select ".trick > .tag", text: /Trick\s*2 \/ 8/
    assert_select ".trick .playing-card, .won-flash, .previous-trick, dialog.table-note, .replay-button", 0

    game.play_card!(game.reload.active_player.playable_cards.first)
    catch_up(game)
    get game_url(game)
    assert_select ".trick .playing-card", 1
    assert_select ".previous-trick, dialog.table-note", 0
  end

  test "hides the last trick once the next trick is led" do
    game = games(:playing_game)

    5.times do
      player = game.reload.active_player
      game.play_card!(player.playable_cards.first)
    end

    catch_up(game)
    get game_url(game)

    assert_select ".trick.-last", 0
    assert_select ".trick > .slot.-filled", 1
    assert_select ".trick > .slot.-winner", 0
    assert_select ".won-flash", 0
    assert_select ".previous-trick .cards .card", 4
    assert_select ".previous-trick .cards .card.-winner", 1
    assert_select "button.previous-trick[aria-haspopup='dialog'][aria-controls='review-1-1']"
    assert_select "dialog#review-1-1" do
      assert_select ".final-trick .playing-card", 4
      assert_select ".final-trick .-winner", 1
      assert_select ".review-value b", text: "+1"
    end
  end

  test "shows the final trick of the previous hand in the hand result, not on the table" do
    game = games(:playing_game)
    winner = players(:playing_game_player_two)
    8.times do |i|
      game.tricks.create!(sequence: i + 1, completed: true, value: 1, winner: winner)
    end
    game.cards.update_all(trick_id: game.tricks.first.id)
    final = game.tricks.find_by!(sequence: 8)
    game.players.order(:order).each.with_index(1) do |player, index|
      player.cards.first.update_columns(trick_id: final.id, trick_sequence: index)
    end
    game.check_round_complete!

    get game_url(game)

    assert_response :success
    assert game.reload.bidding?
    assert_select ".trick", 0
    assert_select ".won-flash", 0
    assert_select "#round-result .final-trick .playing-card", 4
    assert_select "#round-result .final-trick .-winner", 1
  end

  test "the table follows its own live updates and the lobby refreshes the page" do
    get game_url(games(:playing_game))
    assert_select "turbo-cable-stream-source#game-stream:not([data-controller])"
    assert_select ".table-app[data-controller~='live-table']"

    get game_url(games(:one))
    assert_select "turbo-cable-stream-source#game-stream[data-controller='live-refresh']"
  end

  test "opens the table at the last move the player saw" do
    game = games(:playing_game)
    you = players(:playing_game_player_one)
    game.play_card!(you.cards.find_by!(suite: :blue, rank: 3))
    2.times { game.play_card!(game.reload.active_player.playable_cards.first) }

    get game_url(game)

    assert_select ".table-app[data-live-table-behind-value='true'][data-live-table-move-value='1']"
    assert_select ".trick > .slot.-filled", 1
    assert_select ".trick > .slot.-S.-filled"
    assert_select ".replay-button", 0

    catch_up(game)
    get game_url(game)

    assert_select ".table-app[data-live-table-behind-value='false'][data-live-table-move-value='3']"
    assert_select ".trick > .slot.-filled", 3
    assert_select ".replay-button", 1
  end

  test "shows the team's points for the round while playing" do
    game = games(:playing_game)
    game.tricks.create!(sequence: 1, completed: true, value: 6, winner: players(:playing_game_player_three))

    get game_url(game)

    assert_select ".score-pill .team.-us .round", text: "+6"
    assert_select ".score-pill .team.-them .round", text: "0"
  end

  test "shows the previous hand's result and the score history during bidding" do
    game = games(:playing_game)
    bidder = players(:playing_game_player_one)
    8.times do |i|
      game.tricks.create!(sequence: i + 1, completed: true, value: 1, winner: bidder)
    end
    game.cards.update_all(trick_id: game.tricks.first.id)
    game.check_round_complete!

    get game_url(game)

    assert_response :success
    assert_select ".overlay.-round[hidden][data-controller='round-result'][data-round-result-key-value='joffre:game-#{game.id}:round-1']"
    assert_select ".overlay.-round .kicker", text: "Hand 1"
    assert_select ".overlay.-round .title", text: "Bid made"
    assert_select ".overlay.-round .lede", text: "Your team bid 8 and took 8 points."
    assert_select ".overlay.-round .column.-us .delta.-up", text: "+8"
    assert_select ".overlay.-round .column.-us .points", text: "8"
    assert_select ".overlay.-round .penalty, .overlay.-round .countdown", 0
    assert_select ".overlay.-round button[data-action='round-result#dismiss']", text: "Next hand"
    assert_select ".overlay.-menu .score-history tbody tr", 1
    assert_select ".overlay.-menu .score-history td.points .total", text: "8"
  end

  test "a missed bid separates points taken from the change in score for each team" do
    game = games(:bidding_game)
    game.update!(turn_limit: :quick)
    bidder = game.players.find_by!(user: users(:one))
    other = 3 - bidder.team
    game.round_scores.create!(number: 1, team: bidder.team, score: 3)
    game.round_scores.create!(number: 1, team: other, score: 7)
    game.round_scores.create!(number: 2, team: bidder.team, score: -8, points_taken: 1, bidder:, bid_amount: 8)
    game.round_scores.create!(number: 2, team: other, score: 9, points_taken: 9, bidder:, bid_amount: 8)

    get game_url(game)

    assert_select "#round-result .title", text: "Bid missed"
    assert_select "#round-result .lede", text: "Your team bid 8 and took 1 point."
    assert_select "#round-result .tally" do
      assert_equal %w[3 7], css_select(".before").map(&:text)
      assert_equal %w[1 9], css_select(".taken").map(&:text)
      assert_select ".column.-us .delta.-down", text: "−8"
      assert_select ".column.-us .points", text: "−5"
      assert_select ".column.-them .delta.-up", text: "+9"
      assert_select ".column.-them .points", text: "16"
    end
    assert_select "#round-result .penalty", text: "Missing the bid costs your team 8 points."
    assert_select "#round-result .countdown[role=timer]"
  end

  test "the result explains why a lower score wins with the double finish house rule" do
    game = games(:playing_game)
    game.update!(status: :done, bidder_wins_double_finish: true)
    bidder = players(:playing_game_player_one)
    game.round_scores.create!(number: 1, team: 1, score: 43, points_taken: 7, bidder:, bid_amount: 7)
    game.round_scores.create!(number: 1, team: 2, score: 45, points_taken: 3, bidder:, bid_amount: 7)

    get game_url(game)

    assert_select "#game-over .title", text: "Your team wins"
    assert_select "#game-over .lede", text: /Both teams reached/
    assert_select "#game-over .column.-us.-win .points", text: "43"
    assert_select "#game-over .column.-them .points", text: "45"
  end

  test "does not show a round summary before the first round is scored" do
    get game_url(games(:bidding_game))

    assert_response :success
    assert_select ".overlay.-round", 0
    assert_select ".score-history", 0
  end

  test "shows the full score history on the end screen" do
    game = games(:playing_game)
    game.update!(status: :done)
    bidder = players(:playing_game_player_one)
    game.round_scores.create!(number: 1, team: 1, score: 9, points_taken: 9, bidder:, bid_amount: 7)
    game.round_scores.create!(number: 1, team: 2, score: 1, points_taken: 1, bidder:, bid_amount: 7)
    game.round_scores.create!(number: 2, team: 1, score: 39, points_taken: 39, bidder:, bid_amount: 8)
    game.round_scores.create!(number: 2, team: 2, score: 0, points_taken: 0, bidder:, bid_amount: 8)

    get game_url(game)

    assert_response :success
    assert_select ".score-history", 1
    assert_select ".overlay.-game-over .score-history tbody tr", 2
    assert_select ".score-history tbody tr:last-child td.points .total", text: "48"
    assert_select ".overlay.-game-over .column.-us .delta.-up", text: "+47"
  end

  test "the bidder gets a bid grid with pass and a highlighted top bid" do
    game = games(:bidding_game)
    sign_in_as(game.current_bidder.user)

    get game_url(game)

    assert_select ".you-strip .turn-flag", text: "Your turn — make a bid"
    assert_select ".bid-grid button.bid-button.-pass[name='bid[amount]'][value='']", text: "Pass"
    assert_select ".bid-grid button.bid-button[name='bid[amount]']", 8
    assert_select ".bid-grid button.bid-button.-special[value='12']", text: "12"
    assert_select ".bid-foot", text: "Bid the points your team will take · 6–12"
    assert_select ".bid-panel .hand .slot .playing-card", 8
    assert_select ".bid-guide[aria-controls='bid-guide']"
    assert_select "dialog#bid-guide", text: /If your team bids 7/
  end

  test "players waiting to bid see who is bidding and no bid grid" do
    game = games(:bidding_game)
    waiting = game.players.where.not(id: game.current_bidder.id).first
    sign_in_as(waiting.user)

    get game_url(game)

    assert_select ".bid-grid", 0
    assert_select ".you-strip .hint", text: /\A\S.* is bidding…\z/
    assert_select ".seat.-active", 1
  end

  test "shows bids in the seat bubbles while bidding" do
    game = games(:bidding_game)
    first = game.current_bidder
    game.place_bid!(player: first, amount: 7)
    second = game.reload.current_bidder
    game.place_bid!(player: second, amount: nil)

    catch_up(game)
    get game_url(game)

    assert_select ".seat .bubble", text: "bid 7"
    assert_select ".seat .bubble.-pass", text: "pass"
  end

  test "the player to act can play legal cards and sees the rest dimmed" do
    game = games(:playing_game)
    game.play_card!(players(:playing_game_player_one).cards.find_by!(suite: :blue, rank: 3))
    follower = players(:playing_game_player_two)
    sign_in_as(follower.user)

    get game_url(game)

    assert_select ".you-strip .turn-flag", text: "Your turn — play a card"
    assert_select ".suit-tip", text: "Follow blue"
    assert_select ".suit-tip .suit-pip.-blue"
    assert_select ".play-panel[data-hand-refusal-value='You must play a blue card.']"
    assert_select "form.hand[action='#{game_plays_path(game)}'] button.slot.-playable[type=submit][name='play[card_id]']", 4
    assert_select "form.hand button.slot.-dim[type=button][data-action~='click->hand#refuse']", 4
    assert_select ".trick > .slot.-S.-filled", 0
    assert_select ".trick > .slot.-E.-filled .playing-card.-blue"
  end

  test "players waiting to play have no card buttons" do
    game = games(:playing_game)
    sign_in_as(users(:two))

    get game_url(game)

    assert_select "form.hand button", 0
    assert_select "form.hand .slot[role=img]", 8
    assert_select ".you-strip .hint", text: "#{users(:one).name} is playing…"
    assert_select ".trick > .tag", text: /Trick\s*1 \/ 8/
  end

  test "shows the contract and trump in the top bar once a card is led" do
    game = games(:playing_game)
    game.play_card!(players(:playing_game_player_one).cards.find_by!(suite: :green, rank: 2))

    get game_url(game)

    assert_select ".score-pill thead th[scope=col]", text: "Score"
    assert_select ".score-pill thead th.hand-number", text: "Hand 1"
    assert_select ".score-pill tbody th[scope=row]", 2
    assert_select ".seat.-partner .role", text: "Partner"
    assert_select ".trick-count", text: "Trick 1 / 8"
    assert_select ".topbar .contract .name", text: "You"
    assert_select ".topbar .contract .amount", text: "· 8"
    assert_select ".topbar .trump-chip[title='Trump · Green'] .suit-pip.-green"
    assert_select ".seat .bubble.-win", 0
  end

  test "draws each card in hand with its own face" do
    game = games(:playing_game)
    sign_in_as(users(:stranger_one))

    get game_url(game)

    faces = css_select(".hand .playing-card > .face").map { |face| face["src"][%r{cards/(.+)-\h+\.svg}, 1] }
    expected = game.players.find_by!(user: users(:stranger_one)).cards.in_hand.map { |card| card.rank.zero? ? "#{ApplicationController.helpers.card_portrait(card.suite)}-en" : "#{card.suite}-#{card.rank}" }
    assert_equal expected.sort, faces.sort
    assert_includes faces, "red-0-glasses-en"
    assert_select ".hand .slot[aria-label='Red 0, +5'] .card-index[data-rank='0'] strong", text: "+5"
  end

  test "names the countries on the zero cards in French for a French-speaking user" do
    users(:stranger_one).update!(locale: "fr")
    game = games(:playing_game)
    sign_in_as(users(:stranger_one))

    get game_url(game)

    assert_select ".hand .playing-card.-red > .face[src*='cards/red-0-glasses-fr']"
  end

  test "the zero cards follow the switches, with a drawing for each" do
    [
      [ false, false, "brown-0", "red-0" ],
      [ false, true, "brown-0", "red-0-christmas" ],
      [ true, false, "brown-0-glasses", "red-0-glasses" ],
      [ true, true, "brown-0-glasses", "red-0-glasses-christmas" ]
    ].each do |glasses, hats, brown, red|
      features(:glasses_cards).update!(everyone: glasses)
      features(:christmas_hats).update!(everyone: hats)

      { "brown" => brown, "red" => red }.to_a.product(I18n.available_locales).each do |(suite, portrait), locale|
        face = I18n.with_locale(locale) { ApplicationController.helpers.card_face(Card.new(suite:, rank: 0)) }
        assert_equal "cards/#{portrait}-#{locale}.svg", face
        assert Rails.application.assets.load_path.find(face), "missing #{face}"
      end
    end
  end

  test "a chosen player sees the drawings the others at the table do not" do
    game = games(:playing_game)
    features(:glasses_cards).update!(everyone: false)
    features(:christmas_hats).update!(everyone: true)
    features(:glasses_cards).add([ users(:stranger_one) ])

    sign_in_as(users(:stranger_one))
    get game_url(game)
    assert_select ".hand .playing-card.-red > .face[src*='cards/red-0-glasses-christmas-en']"
    assert_includes css_select("[data-live-table-faces-value]").first["data-live-table-faces-value"], "red-0-glasses-christmas-en"

    sign_in_as(game.players.where.not(user: users(:stranger_one)).first.user)
    get game_url(game)
    faces = css_select("[data-live-table-faces-value]").first["data-live-table-faces-value"]
    assert_includes faces, "red-0-christmas-en"
    assert_not_includes faces, "glasses"
  end

  test "has a face for every card in both languages" do
    Card.suites.each_key do |suite|
      (0..7).each do |rank|
        I18n.available_locales.each do |locale|
          face = I18n.with_locale(locale) { ApplicationController.helpers.card_face(Card.new(suite:, rank:)) }
          assert Rails.application.assets.load_path.find(face), "missing #{face}"
        end
      end
    end
  end

  test "the menu offers both languages" do
    get game_url(games(:playing_game))

    assert_select ".overlay.-menu form[action='#{locale_path}'] button.segment", 2
    assert_select ".overlay.-menu button.segment.-on", text: "EN"
    assert_select ".overlay.-menu .rules h4", text: "Bidding"
  end

  test "renders the table in French for a French-speaking user" do
    @user.update!(locale: "fr")
    game = games(:bidding_game)

    get game_url(game)

    assert_select "html[lang=fr]"
    assert_select ".topbar .contract .bid.-pending", text: "Mises…"
    assert_select ".score-pill .team.-us .label", text: /Nous/
    assert_select ".overlay.-menu button.segment.-on", text: "FR"
    assert_select ".overlay.-menu .rules .section-title", text: "Comment jouer au Joffre"
  end

  test "games list marks and lists first the games waiting on you" do
    game = games(:full_game)
    game.update!(status: :bidding)
    sign_in_as(game.current_bidder.user)

    get games_url

    assert_select ".game-item:first-child.-your-turn .title", text: game.name
    assert_select ".game-item.-your-turn .status-badge", text: "Your turn to bid"
    assert_select "#game_#{game.id} time[datetime='#{game.created_at.iso8601}']"
  end

  test "games list distinguishes a turn to play from a turn to bid" do
    game = games(:playing_game)
    sign_in_as(game.turn_player.user)

    get games_url

    assert_select "#game_#{game.id} .status-badge", text: "Your turn to play"
  end

  test "games list does not mark games waiting on someone else" do
    game = games(:full_game)
    game.update!(status: :bidding)
    other = game.players.where.not(id: game.current_bidder.id).first
    sign_in_as(other.user)

    get games_url

    assert_select ".game-item .title", text: game.name
    assert_select ".game-item.-your-turn .title", text: game.name, count: 0
  end

  test "games list offers turn alerts only when push is configured" do
    sign_in_as(users(:one))

    without_vapid_keys do
      get games_url
      assert_select "[data-controller='push-notifications']", count: 0
    end

    with_vapid_keys do
      get games_url
      assert_select "[data-controller='turn-alerts'][data-turn-alerts-public-key-value=?]", Rails.configuration.x.vapid.public_key
    end
  end

  test "going back to your games is a different action from giving up your seat" do
    you = users(:two)
    sign_in_as(you)

    get game_url(games(:playing_game))
    assert_select ".topbar a.back-link[href='#{games_path}'][aria-label='Back to My Games']"
    assert_select ".overlay.-menu a.-back[href='#{games_path}']", text: "Back to My Games"
    assert_select ".overlay.-menu .seat-kept"

    lobby = Game.create!(name: "Waiting", minimum_bid: 6, max_score: 41, players: [ Player.new(user: users(:one), owner: true, dealer: true), Player.new(user: you) ])
    get game_url(lobby)
    assert_select ".game-lobby a[href='#{games_path}']", text: "Back to My Games"
    assert_select ".game-lobby button[data-turbo-confirm]", text: "Give up my seat"
  end

  test "the lobby offers turn alerts" do
    game = games(:one)
    sign_in_as(game.players.first.user)

    with_vapid_keys do
      get game_url(game)
      assert_select ".game-lobby [data-controller='push-notifications']", count: 1
    end
  end

  private

  def catch_up(game)
    game.players.update_all(seen_move: game.moves.maximum(:number))
  end
end
