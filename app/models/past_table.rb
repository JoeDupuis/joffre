class PastTable < GameTable
  attr_reader :move

  def initialize(game, you, move)
    super(game, you)
    @move = move
  end

  def person_in(player)
    move.person_in(player)
  end

  def past?
    true
  end

  def replayable?
    false
  end

  def bidding?
    state["status"] == "bidding"
  end

  def playing?
    state["status"] == "playing"
  end

  def over?
    !bidding? && !playing?
  end

  def dealer?(player)
    player.id == state["dealer_id"]
  end

  def score(team)
    state.dig("scores", team.to_s)
  end

  def round_points(team)
    state.dig("points", team.to_s)
  end

  def hand_number
    state["hand_number"]
  end

  def active_player
    players_by_id[state["turn_id"]]
  end

  def your_turn?
    false
  end

  def hand
    @hand ||= state["hands"].fetch(you.id.to_s, []).map { |card| build_card(card, you) }
  end

  def cards_left(player)
    state["hands"].fetch(player.id.to_s, []).size
  end

  def high_bid
    @high_bid ||= bids_by_player.values.select(&:amount).each_with_index.max_by { |bid, index| [ bid.amount, index ] }&.first
  end

  def trump
    state["trump"]
  end

  def current_trick_cards
    @current_trick_cards ||= state["trick"].map { |card| build_card(card, players_by_id[card["player_id"]]) }
  end

  def last_trick
    @last_trick ||= TrickSummary.from_snapshot(game, state["last_trick"]) unless last_trick_hidden?
  end

  def previous_trick
    @previous_trick ||= TrickSummary.from_snapshot(game, state["previous_trick"]) unless game.hide_last_trick?
  end

  def trick_number
    state["trick_number"]
  end

  def last_round
    @last_round ||= game.round_summaries.find { |summary| summary.number == hand_number - 1 }
  end

  private

  def finished?
    state["status"] == "done"
  end

  def state
    move.state
  end

  def build_card(card, player)
    Card.new(player:, suite: card["suite"], rank: card["rank"])
  end

  def players_by_id
    @players_by_id ||= game.ordered_players.index_by(&:id)
  end

  def bids_by_player
    @bids_by_player ||= state["bids"].to_h { |bid| [ bid["player_id"], Bid.new(player: players_by_id[bid["player_id"]], amount: bid["amount"]) ] }
  end
end
