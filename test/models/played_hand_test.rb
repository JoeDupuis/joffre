require "test_helper"

class PlayedHandTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  setup do
    @people = users(:one, :two, :stranger_one, :stranger_two)
    @game = Game.create!(name: "Recorded", all_players_pass_strategy: :move_dealer, players: [ Player.new(user: @people.first, owner: true, dealer: true) ])
    @people.drop(1).each { |user| @game.players.create!(user:) }
    @game.update!(status: :bidding)
  end

  test "a whole hand is kept, with who played what" do
    seats = @game.ordered_players
    deal = seats.map { |seat| seat.cards.map(&:code).sort }
    @game.place_bid!(player: seats[1], amount: 7)
    3.times { @game.place_bid!(player: @game.current_bidder, amount: nil) }
    order = []
    points = nil
    32.times do |index|
      card = @game.active_player.playable_cards.first
      order << [ seats.index(card.player), card.code, card.player.user_id ]
      @game.play_card!(card)
      points = @game.round_scores.order(:team).pluck(:points_taken) if index == 31
    end

    hand = PlayedHand.played.sole
    assert_equal [ 1, 0, [ 0, 0 ], deal, 1, 7 ], [ hand.number, hand.dealer, hand.scores, hand.deal, hand.declarer, hand.contract ]
    assert_equal points, hand.points
    assert_equal [ "move_dealer", 41 ], hand.rules.values_at("all_players_pass_strategy", "max_score")
    assert_equal [ [ 1, 7 ], [ 2, nil ], [ 3, nil ], [ 0, nil ] ], hand.moves.bid.pluck(:seat, :value)
    assert_equal order, hand.moves.card.pluck(:seat, :value, :user_id)
    assert hand.moves.all?(&:person?)

    following = PlayedHand.unfinished.sole
    assert_equal [ 2, 1 ], [ following.number, following.dealer ]
    assert_equal seats.first(2).map { |seat| @game.team_total_score(seat.team) }, following.scores
  end

  test "the code on the table leads to the hand and the last bid or card made" do
    you = @game.ordered_players.first
    assert_equal "#{@game.id}-1-0", ScreenCode.read(GameTable.new(@game, you).reference)

    @game.place_bid!(player: @game.current_bidder, amount: 7)
    3.times { @game.place_bid!(player: @game.current_bidder, amount: nil) }
    32.times do |index|
      @game.play_card!(@game.active_player.playable_cards.first)
      next if index == 31

      assert_equal "#{@game.id}-1-#{PlayedHand.unfinished.sole.moves.last.number}", ScreenCode.read(GameTable.new(@game.reload, you).reference)
    end

    assert_equal "#{@game.id}-2-0", ScreenCode.read(GameTable.new(@game.reload, you).reference)
    past = @game.moves.order(:number).select { |move| move.bid? || move.card? }.map { |move| ScreenCode.read(PastTable.new(@game, you, move).reference) }
    assert_equal (1..36).map { |number| "#{@game.id}-1-#{number}" }, past
  end

  test "the code on the table stays on the last hand once the game is won" do
    @game.update!(max_score: 1)
    @game.place_bid!(player: @game.current_bidder, amount: 6)
    3.times { @game.place_bid!(player: @game.current_bidder, amount: nil) }
    32.times { @game.play_card!(@game.active_player.playable_cards.first) }

    assert_predicate @game.reload, :done?
    assert_equal "#{@game.id}-1-36", ScreenCode.read(GameTable.new(@game, @game.ordered_players.first).reference)
  end

  test "a hand everyone passed is kept before the cards are dealt again" do
    4.times { @game.place_bid!(player: @game.current_bidder, amount: nil) }

    hand = PlayedHand.passed.sole
    assert_equal [ nil ] * 4, hand.moves.map(&:value)
    assert_equal 32, hand.deal.flatten.uniq.size
    assert_equal 1, PlayedHand.unfinished.sole.dealer
  end

  test "bots and bots standing in are told apart from people" do
    bot = Bot.free_for(@game)
    @game.current_bidder.update!(user: bot)
    @game.reload.place_bid!(player: @game.current_bidder, amount: nil, by_bot: true)
    @game.current_bidder.update!(missed_turns: Player::AWAY_AFTER)
    @game.place_bid!(player: @game.current_bidder, amount: nil, by_bot: true)
    @game.place_bid!(player: @game.current_bidder, amount: 6)

    moves = PlayedHand.unfinished.sole.moves
    assert_equal %w[ bot stand_in person ], moves.map(&:actor)
    assert_equal [ Bot::VERSION, Bot::VERSION, nil ], moves.map(&:bot_version)
    assert_equal [ Bot::STYLES[bot.name].to_s, "steady", nil ], moves.map(&:bot_style)
    assert_equal [ "easy", "easy", nil ], moves.map(&:bot_level)
    assert_equal bot, moves.first.user
  end

  test "a game already going when recording began still plays on" do
    PlayedHand.delete_all

    assert @game.place_bid!(player: @game.current_bidder, amount: 6).persisted?
    assert_empty PlayedHand.all
  end

  test "hands outlive the account and the game, without the player" do
    user = @game.current_bidder.user
    @game.place_bid!(player: @game.current_bidder, amount: 6)
    AccountDeletion.new(user).perform
    Game.find(@game.id).destroy!

    hand = PlayedHand.sole
    assert_nil hand.game
    assert_equal [ [ nil, 6 ] ], hand.moves.pluck(:user_id, :value)
  end
end
