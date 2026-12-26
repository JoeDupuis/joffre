class GameTable
  Seat = Struct.new(:player, :position, keyword_init: true)

  POSITIONS = { 1 => :left, 2 => :partner, 3 => :right }.freeze
  TRICK_SLOTS = { left: "W", partner: "N", right: "E", you: "S" }.freeze
  TRICKS_PER_HAND = 8
  MAX_BID = Game::MAXIMUM_BID
  HURRY = 60_000

  attr_reader :game, :you

  def initialize(game, you)
    @game = game
    @you = you
  end

  def past?
    false
  end

  def move
    replay.latest
  end

  def reference
    ScreenCode.write(game.id, finished? ? hand_number - 1 : hand_number, moves_this_hand)
  end

  def replayable?
    replay.anything_since_your_move?
  end

  def bidding?
    game.bidding?
  end

  def playing?
    game.playing?
  end

  def over?
    game.over?
  end

  def dealer?(player)
    player.dealer?
  end

  def seats
    @seats ||= begin
      order = game.ordered_players
      index = order.index(you)
      POSITIONS.map { |offset, position| Seat.new(player: order[(index + offset) % 4], position:) }
    end
  end

  def names
    @names ||= PlayerNames.new(seats.filter_map { |seat| seat.player&.user }, faces: true)
  end

  def player_at(position)
    return you if position == :you

    seats.find { |seat| seat.position == position }&.player
  end

  def person_in(player)
    player.user
  end

  def position_of(player)
    return :you if player == you

    seats.find { |seat| seat.player == player }&.position
  end

  def us
    you.team
  end

  def them
    us == 1 ? 2 : 1
  end

  def teammate?(player)
    player.team == us
  end

  def score(team)
    game.team_total_score(team)
  end

  def round_points(team)
    game.team_round_points(team)
  end

  def uncollected_trick
    last_trick if playing?
  end

  def collected_points(team)
    trick = uncollected_trick
    points = round_points(team)
    return points unless trick

    points -= trick.value if trick.winner.team == team
    points += Game::INSULT if trick.insulted_team == team
    points
  end

  def hand_number
    game.current_round_number
  end

  def active_player
    return game.current_bidder if game.bidding?

    game.active_player if game.playing?
  end

  def your_turn?
    active_player == you && !you.away?
  end

  def missing_player
    return @missing_player if defined?(@missing_player)

    @missing_player = (game.missing_player if !past? && game.may_vote_for_stand_in?(you))
  end

  def stand_in_question?
    missing_player.present? && !you.voted_for_stand_in? && game.stand_in_votes.positive?
  end

  def turn_left
    return if past? || game.turn_ends_at.nil? || active_player.nil?

    ((game.turn_ends_at - Time.current) * 1000).round
  end

  def urgent?
    return false if past? || over?

    you.away? || (your_turn? && turn_left.present? && turn_left < HURRY)
  end

  def bot_played_for_you?
    you.missed_turns.positive? && !you.away?
  end

  def result_time
    Move::RESULT_HOLD if game.short_turns?
  end

  def hand
    @hand ||= you.cards.in_hand.order(:suite, :rank).to_a
  end

  def playable_card_ids
    @playable_card_ids ||= your_turn? && playing? ? you.playable_cards.pluck(:id).to_set : Set.new
  end

  def cards_left(player)
    player.cards.in_hand.count
  end

  def high_bid
    @high_bid ||= game.highest_bid
  end

  def bid_for(player)
    bids_by_player[player.id]
  end

  def bid_options
    (game.minimum_bid_for(you)..MAX_BID).to_a
  end

  def can_pass?
    !(game.dealer_must_bid? && you.dealer? && high_bid.nil?)
  end

  def trump
    @trump ||= game.trump_suit if game.playing?
  end

  def current_trick_cards
    @current_trick_cards ||= game.current_trick.cards.order(:trick_sequence).to_a
  end

  def last_trick
    return @last_trick if defined?(@last_trick)

    @last_trick = if last_trick_hidden?
      nil
    elsif game.bidding? || game.done?
      game.last_hand_trick_summary
    elsif game.playing? && current_trick_cards.empty?
      TrickSummary.from_trick(game.last_completed_trick)
    end
  end

  def last_trick_hidden?
    game.hide_last_trick? && (!playing? || (move.present? && move.number <= you.cleared_move))
  end

  def previous_trick
    return @previous_trick if defined?(@previous_trick)

    @previous_trick = TrickSummary.from_trick(game.last_completed_trick) if game.playing? && current_trick_cards.any? && !game.hide_last_trick?
  end

  def show_trick?
    !bidding? && (playing? || last_trick.present?)
  end

  def trick_cards_by_position
    cards = last_trick ? last_trick.cards : current_trick_cards
    cards.index_by { |card| position_of(card.player) }
  end

  def trick_number
    game.tricks.where(completed: true).count + 1
  end

  def led_suit
    current_trick_cards.first&.suite
  end

  def last_round
    @last_round ||= game.last_round_summary
  end

  def show_last_round?
    bidding? && last_round&.bid_known?
  end

  def last_round_read?
    deal_number.positive? && you.cleared_move >= deal_number
  end

  def deal_number
    @deal_number ||= game.moves.deal.where(number: ..move&.number.to_i).maximum(:number).to_i
  end

  def seen?
    move.present? && move.number <= you.seen_move
  end

  def winning_team
    game.winning_team
  end

  private

  def finished?
    game.done?
  end

  def moves_this_hand
    bids_by_player.size + (trick_number - 1) * Game::SEATS + current_trick_cards.size
  end

  def replay
    @replay ||= Replay.new(game, you)
  end

  def bids_by_player
    @bids_by_player ||= game.bids.index_by(&:player_id)
  end
end
