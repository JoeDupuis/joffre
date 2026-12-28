require "application_system_test_case"

class FullGameTest < ApplicationSystemTestCase
  SEATS = %i[alice bob carol dave].freeze
  POINTS_PER_HAND = 10
  MAX_HANDS = 12

  def self.expected_seconds(test)
    test.include?("whole_game") ? 100 : 20
  end

  setup do
    @users = (SEATS + [ :eve ]).index_with do |seat|
      User.create!(name: seat.to_s.capitalize, email_address: "#{seat}@joffre.test", password: "password")
    end
  end

  test "four players play a whole game from their own browsers until a team wins" do
    srand(2026)
    game = set_up_game(max_score: 10)

    hands = 0
    until game.reload.over?
      flunk "game did not finish within #{MAX_HANDS} hands" if hands >= MAX_HANDS
      play_hand(game)
      hands += 1
      assert_hand_scored(game, hands)
    end

    assert_predicate game, :done?
    winners = game.players.where(team: game.winning_team).map { |player| seat_of(player) }

    SEATS.each do |seat|
      as(seat) do
        within("#game-over") do
          assert_text winners.include?(seat) ? "Your team wins" : "Opponents win"
        end
        click_on "Back to My Games"
        click_on "Finished games (1)"
        assert_selector ".game-item", text: "Friday night"
      end
    end
  end

  test "passing all around redeals with the next dealer" do
    game = set_up_game(max_score: 41, all_pass: "Move dealer and reshuffle")
    first_dealer = game.dealer

    4.times do
      bidder = game.reload.turn_player
      as(seat_of(bidder)) do
        assert_text "Your turn — make a bid"
        click_on "Pass"
      end
      wait_until { game.reload.turn_player != bidder }
    end

    assert_predicate game.reload, :bidding?
    assert_not_equal first_dealer, game.dealer
    assert_equal 0, game.bids.count
    assert_equal [ 8 ], game.players.map { |player| player.cards.in_hand.count }.uniq

    as(seat_of(game.turn_player)) { assert_text "Your turn — make a bid" }
  end

  test "the dealer has to bid when everyone else passes" do
    game = set_up_game(max_score: 41)
    dealer = game.dealer

    3.times do
      bidder = game.reload.turn_player
      as(seat_of(bidder)) { click_on "Pass" }
      wait_until { game.reload.turn_player != bidder }
    end

    assert_equal dealer, game.turn_player
    as(seat_of(dealer)) do
      assert_text "as dealer you must bid"
      assert_no_button "Pass"
      click_on "12"
    end

    wait_until { game.reload.playing? }
    assert_equal dealer, game.highest_bid.player
    as(seat_of(dealer)) { assert_text "Your turn — play a card" }
  end

  test "three votes end a stalled game for everyone" do
    game = set_up_game(max_score: 41)

    as(:alice) do
      open_menu
      accept_confirm { click_on "Vote to end the game" }
      assert_text "Your vote to end the game is in."
      open_menu
      assert_text "1 of 3 votes to end"
    end

    as(:bob) do
      open_menu
      assert_text "1 of 3 votes to end · Alice"
      accept_confirm { click_on "Vote to end the game" }
      assert_text "Your vote to end the game is in."
      open_menu
      click_on "Take back my vote"
      assert_text "Your vote to end the game was taken back."
      open_menu
      assert_text "1 of 3 votes to end"
      accept_confirm { click_on "Vote to end the game" }
      assert_text "Your vote to end the game is in."
    end

    as(:carol) do
      open_menu
      assert_text "2 of 3 votes to end"
      accept_confirm { click_on "Vote to end the game" }
      within("#game-over") { assert_text "The table called it" }
    end

    assert_predicate game.reload, :ended?

    as(:dave) do
      within("#game-over") { assert_text "The table called it" }
      assert_no_selector ".bid-grid"
    end
  end

  test "the owner hands a seat to a friend who picks up the hand" do
    Friendship.create!(user: @users[:alice], friend: @users[:eve], pending: false)
    game = set_up_game(max_score: 41)
    seat = game.players.find_by!(user: @users[:dave])
    hand = cards_of(seat)

    as(:alice) do
      open_menu
      within(".replace-row", text: "Dave") do
        find("select[aria-label='Replace Dave with']").select("Eve")
        accept_confirm { click_on "Swap" }
      end
      assert_selector ".seat", text: "Eve"
      assert_no_selector ".seat", text: "Dave"
    end

    assert_equal @users[:eve], seat.reload.user
    assert_equal hand, cards_of(seat)

    as(:dave) do
      visit game_path(game)
      assert_current_path games_path
      assert_no_selector ".game-item", text: "Friday night"
    end

    as(:eve) do
      sign_in(:eve)
      click_on "My Games"
      click_on "Friday night"
      assert_selector ".hand .slot", count: 8
      assert_no_selector ".seat", text: "Dave"
    end

    play_bidding(game)
    assert_predicate game.reload, :playing?
    4.times { play_turn(game) }
    assert_equal 1, game.tricks.where(completed: true).count
  end

  private

  def as(seat)
    @last_seat = seat
    using_session(seat) do
      yield
    rescue Minitest::Assertion, StandardError
      take_screenshot
      raise
    end
  end

  def sign_in(seat)
    visit password_session_path
    fill_in "email_address", with: @users[seat].email_address
    fill_in "password", with: "password"
    click_on "Sign in"
    assert_text "Welcome to Joffre"
  end

  def set_up_game(max_score:, all_pass: nil)
    code = nil

    as(:alice) do
      sign_in(:alice)
      click_on "New Game"
      fill_in "Name", with: "Friday night"
      find("summary", text: "Customize the rules").click
      fill_in "Target score", with: max_score
      select all_pass, from: "If all players pass" if all_pass
      click_on "Create Game"
      assert_selector "h1", text: "Friday night"
      code = find(".share-game .code").text
    end

    SEATS.drop(1).each do |seat|
      as(seat) do
        sign_in(seat)
        click_on "Join Game"
        fill_in "Game Code", with: code.downcase
        click_on "Join Game"
        assert_selector "h1", text: "Friday night"
      end
    end

    as(:alice) do
      assert_text "Teams (4/4 players)"
      within(team(1)) do
        within(".player", text: "Bob") { click_on "→ Move to Team 2" }
      end
      within(team(2)) { assert_text "Bob" }
      within(team(2)) do
        within(".player", text: "Carol") { click_on "← Move to Team 1" }
      end
      within(team(1)) { assert_text "Carol" }
      click_on "Start Game"
      assert_selector ".hand-number", text: /hand 1/i
    end

    SEATS.each do |seat|
      as(seat) { assert_selector ".hand .slot", count: 8 }
    end

    Game.find_by!(game_code: code)
  end

  def play_hand(game)
    play_bidding(game)
    32.times { play_turn(game) }
  end

  def play_bidding(game)
    while game.reload.bidding?
      bidder = game.turn_player
      bids = game.bids.count
      opening = game.highest_bid.nil?

      as(seat_of(bidder)) do
        clear_overlays
        assert_text "Your turn — make a bid"
        click_on opening ? game.minimum_bid.to_s : "Pass"
      end

      wait_until { !game.reload.bidding? || game.bids.count != bids }
    end
  end

  def play_turn(game)
    player = game.reload.turn_player
    cards_left = player.cards.in_hand.count

    as(seat_of(player)) do
      assert_text "Your turn — play a card"
      assert_selector ".hand .slot", count: cards_left
      find(".hand .slot.-playable", match: :first).click
    end

    wait_until { player.cards.in_hand.count != cards_left }
  end

  def assert_hand_scored(game, number)
    game.reload
    scores = game.round_scores.where(number:).index_by(&:team)
    assert_equal POINTS_PER_HAND, scores.values.sum(&:points_taken)

    bidding_team = scores.values.first.bidder.team
    bid = scores.values.first.bid_amount
    scores.each_value do |score|
      expected = score.team == bidding_team && score.points_taken < bid ? -bid : score.points_taken
      assert_equal expected, score.score
    end

    return if game.over?

    SEATS.each do |seat|
      as(seat) do
        team = game.players.find_by!(user: @users[seat]).team
        within("#round-result") do
          assert_text(/hand #{number}/i)
          assert_selector ".column.-us .points", exact_text: score_label(game.team_total_score(team))
          assert_selector ".column.-them .points", exact_text: score_label(game.team_total_score(3 - team))
        end
      end
    end
  end

  def score_label(score)
    score.negative? ? "−#{score.abs}" : score.to_s
  end

  def cards_of(player)
    player.cards.in_hand.map { |card| [ card.suite, card.rank ] }.sort
  end

  def clear_overlays
    find("#table-menu button[aria-label='Close']").click if has_selector?("#table-menu", wait: 0)
    click_on "Next hand" if has_selector?("#round-result", wait: 0)
  end

  def open_menu
    find("button[aria-label='Menu']").click unless has_selector?("#table-menu", wait: 0)
    assert_selector "#table-menu"
  end

  def wait_until(timeout: 10)
    deadline = Time.current + timeout
    until yield
      if Time.current > deadline
        using_session(@last_seat) { take_screenshot }
        flunk "timed out waiting for the server (#{caller_locations(1, 2).last})"
      end
      sleep 0.05
    end
  end

  def team(number)
    find(".team .heading", exact_text: "Team #{number}").ancestor(".team")
  end

  def seat_of(player)
    @users.key(player.user)
  end
end
