require "test_helper"

class DashboardControllerTest < ActionDispatch::IntegrationTest
  test "dashboard requires authentication" do
    get root_url
    assert_redirected_to new_session_path

    sign_in_as(users(:one))
    get root_url
    assert_response :success
  end

  test "the last active game can be resumed while someone else bids" do
    game = games(:bidding_game)
    player = game.players.where.not(id: game.turn_player.id).first
    player.user.players.where.not(game:).update_all(hidden: true)
    sign_in_as(player.user)

    get root_url

    assert_select ".hero .identity .name", text: player.user.name
    assert_select ".up-next-game[href='#{game_path(game)}'] .deal", "Hand 1"
    assert_select ".up-next-game .status-badge.-active", 0
    assert_select ".up-next-game .game-score .side", 2
  end

  test "the most recently visited table comes first among games waiting on the player" do
    user = users(:one)
    active = games(:bidding_game, :started_game)
    user.players.where.not(game: active).update_all(hidden: true)
    active.each_with_index do |game, index|
      3.times { game.bids.create!(player: game.current_bidder, amount: nil) }
      game.dealer.update!(last_seen_at: (index + 1).minutes.ago)
    end
    sign_in_as(user)

    get root_url
    assert_select ".up-next-game", count: 1
    assert_select ".up-next-game[href='#{game_path(active.first)}'] .status-badge", "Your turn to bid"
    assert_select ".home-nav a[href='#{games_path}'] .count-badge", "2"
  end

  test "keeps Cloudflare from hiding email addresses" do
    sign_in_as(users(:one))
    get settings_url

    protected_html = response.body[/<!--email_off-->(.*)<!--\/email_off-->/m, 1]
    assert_includes protected_html.to_s, users(:one).email_address
  end
end
