require "test_helper"

class RuleOptionsTest < ActiveSupport::TestCase
  setup do
    @bidding = games(:bidding_game)
    @playing = games(:playing_game)
  end

  test "a dealer who can match wins the bidding with an equal bid" do
    @bidding.update!(dealer_can_match: true)
    bid_until_dealer(7)

    assert_equal 7, @bidding.minimum_bid_for(@bidding.dealer)
    @bidding.place_bid!(player: @bidding.dealer, amount: 7)

    assert_predicate @bidding, :playing?
    assert_equal @bidding.dealer, @bidding.highest_bid.player
  end

  test "a dealer cannot match without the option" do
    bid_until_dealer(7)

    assert_equal 8, @bidding.minimum_bid_for(@bidding.dealer)
  end

  test "a bid of 12 waits for a dealer who can match" do
    @bidding.update!(dealer_can_match: true)
    @bidding.place_bid!(player: @bidding.turn_player, amount: 12)
    assert_predicate @bidding, :bidding?

    2.times { @bidding.place_bid!(player: @bidding.turn_player, amount: nil) }
    assert_equal [ 12 ], GameTable.new(@bidding, @bidding.dealer).bid_options
    @bidding.place_bid!(player: @bidding.dealer, amount: 12)

    assert_equal @bidding.dealer, @bidding.highest_bid.player
  end

  test "the insult costs the Joffre player's team 5 points" do
    @playing.update!(insult_penalty: true)
    trick = insulting_trick

    assert_equal 2, trick.insulted_team
    assert_equal 3, @playing.team_round_points(1)
    assert_equal(-5, @playing.team_round_points(2))
  end

  test "there is no insult without the option" do
    trick = insulting_trick

    assert_nil trick.insulted_team
    assert_equal 0, @playing.team_round_points(2)
  end

  test "the bidder wins a double finish with the option" do
    scores = [ [ 1, 42 ], [ 2, 50 ] ].map { |team, score| @playing.round_scores.create!(number: 1, team:, score:, bidder: players(:playing_game_player_one)) }

    assert_equal 2, @playing.reload.winning_team
    @playing.update!(bidder_wins_double_finish: true)
    assert_equal 1, @playing.winning_team

    @playing.update!(status: :done)
    assert_predicate @playing, :won_by_bidding?
    scores.last.update!(score: 41)
    assert_not_predicate @playing.reload, :won_by_bidding?

    scores.first.update!(score: 40)
    assert_equal 2, @playing.reload.winning_team
  end

  test "players who left the app a week ago are not needed to end a game" do
    seats = @playing.players.order(:id).to_a
    assert_equal 3, @playing.end_votes_needed

    seats.last(2).each { |player| player.user.update!(last_active_at: 8.days.ago) }
    assert_equal 2, @playing.end_votes_needed

    seats.last.update!(voted_to_end: true)
    assert_equal 3, @playing.end_votes_needed
  end

  test "players are told when a bid of 12 cannot be beaten" do
    @bidding.update!(dealer_can_match: true)
    @bidding.place_bid!(player: @bidding.turn_player, amount: 12)

    assert_empty GameTable.new(@bidding, @bidding.turn_player).bid_options
  end

  private

  def bid_until_dealer(amount)
    @bidding.place_bid!(player: @bidding.turn_player, amount:)
    2.times { @bidding.place_bid!(player: @bidding.turn_player, amount: nil) }
  end

  def insulting_trick
    @playing.cards.destroy_all
    @playing.tricks.destroy_all
    trick = @playing.tricks.create!(sequence: 1)
    seats = @playing.players.order(:order).to_a
    [ [ :brown, 0 ], [ :red, 0 ], [ :blue, 3 ], [ :green, 4 ] ].each_with_index do |(suite, rank), index|
      trick.add_card(@playing.cards.create!(player: seats[index], suite:, rank:))
    end
    trick.reload
  end
end
