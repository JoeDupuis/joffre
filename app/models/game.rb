class Game < ApplicationRecord
  enum :status, { pending: 0, bidding: 1, playing: 2, done: 3, ended: 4 }
  SEATS = 4
  MINIMUM_BIDS = [ 5, 6, 7 ].freeze
  MAXIMUM_BID = 12
  INSULT = 5
  include TurnClock
  include PublicTable
  include StandInVote

  HOUSE_RULES = %w[ insult_penalty dealer_can_match bidder_wins_double_finish hide_last_trick ].freeze
  RULES = [ *%w[ turn_limit minimum_bid max_score all_players_pass_strategy ], *HOUSE_RULES ].freeze
  NAME_LIMIT = 60
  NAMES_REMEMBERED = 10
  FINISHED_PAGE = 20
  CODE_CHARACTERS = [ *"A".."Z", *"2".."9" ].without("I", "L", "O").freeze
  enum :all_players_pass_strategy, { move_dealer: 0, dealer_must_bid: 1 }
  broadcasts_refreshes

  validate :startable, if: :starting?
  after_update :setup_bidding_phase!, if: :just_started_bidding?

  belongs_to :rematch, class_name: "Game", optional: true
  has_one :original, class_name: "Game", foreign_key: :rematch_id, dependent: :nullify
  has_many :moves, dependent: :delete_all
  has_many :messages, dependent: :delete_all
  has_many :invitations, dependent: :destroy
  has_many :players, dependent: :destroy
  has_many :users, through: :players
  has_many :cards, dependent: :destroy
  has_many :bids, dependent: :destroy
  has_many :tricks, dependent: :destroy
  has_many :round_scores, dependent: :destroy
  has_many :played_hands, dependent: :nullify

  normalizes :name, with: ->(name) { PlayerNames.clean(name) }

  validates :name, presence: true
  validates :name, length: { maximum: NAME_LIMIT }, if: :name_changed?
  validates :game_code, presence: true, uniqueness: true
  validates :minimum_bid, inclusion: { in: MINIMUM_BIDS }
  validates :max_score, numericality: { only_integer: true, greater_than: 0 }

  before_validation :generate_game_code, on: :create

  def self.with_usual_rules(user)
    usual = user.owned_games.where.missing(:original).order(:id).last
    new(usual ? usual.slice(*RULES) : {})
  end

  def self.suggested_name(user)
    recent = user.owned_games.order(id: :desc).limit(NAMES_REMEMBERED).pluck(:name)
    (I18n.t("games.names") - recent).sample
  end

  def self.with_code(code)
    among_friends.find_by(game_code: code.gsub(/\s/, "").upcase) if code.present?
  end

  scope :finished, -> { where(status: [ :done, :ended ]) }
  scope :unfinished, -> { where.not(status: [ :done, :ended ]) }
  scope :without_blocks_for, ->(user) {
    blocked = Silence.blocked
    where.not(id: Player.where(user_id: blocked.where(user:).select(:other_id)).or(Player.where(user_id: blocked.where(other: user).select(:user_id))).select(:game_id))
  }

  def kept_apart_from?(user)
    seated = players.loaded? ? players.map(&:user_id) : players.select(:user_id)
    Silence.blocked.between(user, seated).exists?
  end

  def reload(...)
    forget_seats
    super
  end

  def seating
    Seating.new(self)
  end

  def owner
    players.owner.first&.user
  end

  def dealer
    players.dealer.sole
  end

  def teams_balanced?
    players.team_one.count == 2 && players.team_two.count == 2
  end

  def in_progress?
    bidding? || playing?
  end

  def over?
    done? || ended?
  end

  def end_votes_needed
    humans = players.includes(:user).reject { |player| player.user.bot? }
    present = humans.count { |player| !player.user.gone? || player.voted_to_end? }
    [ present, humans.size - 1 ].min.clamp(1..)
  end

  def end_if_agreed!
    update!(status: :ended) if in_progress? && end_votes.positive? && end_votes >= end_votes_needed
  end

  def end_votes
    players.where(voted_to_end: true).count
  end

  def vote_to_end!(user)
    with_lock do
      raise ArgumentError, "Public games end when everyone has left" if public?
      raise ArgumentError, "Game is not in progress" unless in_progress?

      seat_for!(user).update!(voted_to_end: true)
      end_if_agreed!
    end
  end

  def withdraw_end_vote!(user)
    with_lock do
      raise ArgumentError, "Game is not in progress" unless in_progress?

      seat_for!(user).update!(voted_to_end: false)
    end
  end

  def rematch!(user)
    with_lock do
      raise ArgumentError, "Game is not over" unless over?
      raise ArgumentError, "Public games have no rematch" if public?
      raise ArgumentError, "Not a player in this game" unless players.exists?(user:)
      return rejoin_rematch!(user) if rematch

      update!(rematch: Game.create!(slice(*RULES).merge(name: name.first(NAME_LIMIT))))
      staying_together(ordered_players(dealer), user).each do |player|
        seat = rematch.players.create!(user: player.user, team: player.team, dealer: player.dealer?, owner: player.user == user, bots_settled_later: true)
        GameInviteNotificationJob.perform_later(seat) unless seat.owner? || seat.user.bot?
      end
      Bot.recast(rematch)
      rematch
    end
  end

  def replacement_candidates(leaving = nil)
    owner_user = owner
    return [] unless owner_user

    friends = owner_user.all_friends - users
    apart = Silence.blocked.between(users.to_a - [ leaving&.user ], friends).pluck(:user_id, :other_id).flatten
    friends.reject { |friend| apart.include?(friend.id) }
  end

  def replace_player!(player, user)
    with_lock do
      raise ArgumentError, "Game is not in progress" unless in_progress?
      raise ArgumentError, "Player is not in this game" unless player.game_id == id
      raise ArgumentError, "Not a friend of the owner" unless user&.bot? || replacement_candidates(player).include?(user)

      hand_over_ownership!(player) if user.bot? && player.owner?
      change_seat!(player, user)
    end
  end

  def give_up_seat!(user)
    with_lock do
      player = seat_for!(user)
      if other_humans(player).none?
        destroy!
      elsif pending? && public?
        leave_waiting_table!(player)
      else
        hand_over_ownership!(player) if player.owner?
        pending? ? player.destroy! : change_seat!(player, Bot.free_for(self))
      end
    end
  end

  def bot_can_replace?(player)
    !player.user.bot? && (!player.owner? || other_humans(player).any?)
  end

  def seat_bots!(count, team: nil)
    with_lock do
      raise ArgumentError, "Game has started" unless pending?
      raise ArgumentError, "No free seat" unless seating.free_team(team)

      seats = [ count, seating.free ].min
      seats.times { players.create!(user: Bot.free_for(self), team: seating.free_team(team)) }
    end
  end

  def invite!(friend, by:, team: nil)
    with_lock do
      raise ArgumentError, "Game has started" unless pending?
      raise ArgumentError, "Public games take no invites" if public?
      raise ArgumentError, "Not a player in this game" unless players.exists?(user: by)
      raise ArgumentError, "Not a friend of the inviter" unless by.all_friends.include?(friend)
      raise ArgumentError, "Already in this game" if players.exists?(user: friend)
      raise ArgumentError, "Blocked by someone at the table" if kept_apart_from?(friend)

      invitation = invitations.find_or_initialize_by(user: friend)
      raise ArgumentError, "Already invited" if invitation.persisted? && invitation.pending?

      team = seating.free_team(team)
      raise ArgumentError, "No free seat" unless team

      invitation.update!(inviter: by, team:, status: :pending)
      InvitationNotificationJob.perform_later(invitation)
      invitation
    end
  end

  def accept_invitation!(user)
    with_lock do
      raise ArgumentError, "Not invited" unless invitations.pending.exists?(user:)

      players.create!(user:)
    end
  end

  def deal_cards!
    raise ArgumentError, "Game must have exactly 4 players" unless players.count == 4

    cards.destroy_all
    deck = Card.deck
    player_list = players.to_a

    deck.each_with_index do |card_attrs, index|
      player = player_list[index % 4]
      cards.create!(card_attrs.merge(player: player))
    end
  end

  def bidding_order
    return [] unless players.count == 4

    ordered_players(dealer).rotate(1)
  end

  def current_bidder
    order = bidding_order
    return nil if order.empty?

    bid_count = bids.count
    order[bid_count % 4]
  end

  def highest_bid
    bids.where.not(amount: nil).order(amount: :desc, id: :desc).first
  end

  def minimum_bid_for(player)
    high = highest_bid&.amount
    return minimum_bid unless high

    dealer_can_match? && player == dealer ? high : high + 1
  end

  def turn_player
    if bidding?
      current_bidder
    elsif playing?
      active_player
    end
  end

  def turn_key
    [ current_round_number, dealer.id, bids.count, cards.played.count ].join("-")
  end

  def turn_number
    moves.maximum(:number).to_i
  end

  def between_turns?
    if bidding?
      all_players_passed? || bid_complete?
    elsif playing?
      all_cards_played?
    end
  end

  def place_bid!(player:, amount:, turn: nil, by_bot: false)
    line = nil
    bid = with_lock do
      check_turn!(turn)
      check_bot_may_play!(player) if by_bot
      bid = bids.build(player: player, amount: amount)

      if bid.save
        count_turn!(player, by_bot:)
        line = Bot::Banter.after_bid(self, bid)
        Move.record!(self, :bid, player:, by_bot:)
        played_hand = PlayedHand.current(self)
        played_hand&.record!(:bid, player:, value: bid.amount, by_bot:)
        if all_players_passed?
          played_hand&.passed!
          handle_all_players_passed!
          Move.record!(self, :redeal)
        elsif bid_complete?
          update!(status: :playing)
          Move.record!(self, :contract)
        end
        start_turn!(just_played: (player unless by_bot))
      end

      bid
    end

    announce_move if bid.persisted?
    Bot::Banter.say_soon(self, line)
    bid
  end

  def handle_all_players_passed!
    if move_dealer?
      rotate_dealer!
    end
    bids.destroy_all
    deal_cards!
    PlayedHand.start!(self)
  end

  def current_trick
    tricks.where(completed: false).first || Trick.new(game_id: id, sequence: next_trick_sequence)
  end

  def next_trick_sequence
    (tricks.maximum(:sequence) || 0) + 1
  end

  def play_order
    return [] unless players.count == 4
    return [] unless playing?

    starting_player = if first_trick?
                        highest_bid.player
    else
                        last_trick_winner
    end
    ordered_players(starting_player)
  end

  def first_trick?
    tricks.where(completed: true).empty?
  end

  def last_trick_winner
    tricks.where(completed: true).order(sequence: :desc).first.winner
  end

  def trump_suit
    tricks.find_by(sequence: 1)&.led_suit
  end

  def active_player
    order = play_order
    return nil if order.empty?

    cards_played = current_trick.cards.count
    return nil if cards_played >= 4

    order[cards_played]
  end

  def play_card!(card, turn: nil, by_bot: false)
    line = nil
    with_lock do
      check_turn!(turn)
      card.reload
      check_bot_may_play!(card.player) if by_bot
      raise ArgumentError, I18n.t("games.plays.not_your_turn") unless active_player == card.player
      raise ArgumentError, I18n.t("games.plays.not_in_hand") unless card.trick_id.nil?

      trick = current_trick
      trick.save! if trick.new_record?

      if trick.led_suit.present? && trick.requires_following?(card.player)
        raise ArgumentError, I18n.t("games.plays.must_follow_suit") unless card.suite == trick.led_suit
      end

      trick.add_card(card)
      count_turn!(card.player, by_bot:)
      Move.record!(self, :card, player: card.player, by_bot:)
      PlayedHand.current(self)&.record!(:card, player: card.player, value: card.code, by_bot:)

      line = Bot::Banter.after_hand(self) if all_cards_played?
      check_round_complete!
      start_turn!(just_played: (card.player unless by_bot))
    end

    announce_move
    Bot::Banter.say_soon(self, line)
    card
  end

  def all_cards_played?
    cards.reload.in_hand.count == 0
  end

  def check_round_complete!
    return unless all_cards_played?

    PlayedHand.current(self)&.finish!
    update!(last_hand_trick: TrickSummary.snapshot(last_completed_trick))
    calculate_and_save_round_scores!
    rotate_dealer!

    if game_complete?
      update!(status: :done)
      Move.record!(self, :over)
    else
      reset_for_bidding!
      Move.record!(self, :deal)
    end
  end

  def rotate_dealer!
    current_dealer = dealer
    new_dealer = players.find(ordered_players(current_dealer)[1].id)

    current_dealer.update!(dealer: false)
    new_dealer.update!(dealer: true)
  end

  def reset_for_bidding!
    players.update_all(voted_to_end: false)
    bids.destroy_all
    deal_cards!
    tricks.destroy_all
    PlayedHand.start!(self)
    update!(status: :bidding)
  end

  def ordered_players(first_player = nil)
    @ordered_players ||= players.order(:order).to_a
    return @ordered_players unless first_player.present?
    index = @ordered_players.index(first_player)
    @ordered_players.rotate(index)
  end

  def current_round_number
    (round_scores.maximum(:number) || 0) + 1
  end

  def team_total_score(team)
    round_scores.where(team: team).sum(:score)
  end

  def team_round_points(team)
    completed = tricks.where(completed: true)
    completed.where(winner: players.where(team:)).sum(:value) - INSULT * completed.where(insulted_team: team).count
  end

  def last_completed_trick
    tricks.where(completed: true).order(sequence: :desc).first
  end

  def last_hand_trick_summary
    TrickSummary.from_snapshot(self, last_hand_trick)
  end

  def round_summaries
    totals = Hash.new(0)
    recorded = PlayedHand.bidders_in(self)

    round_scores.includes(bidder: :user).order(:number, :team).group_by(&:number).map do |number, rows|
      by_team = rows.index_by(&:team)
      by_team.each { |team, row| totals[team] += row.score }
      RoundSummary.new(number:, rows: by_team, totals: totals.dup, bid_by: recorded.fetch(number) { rows.first.bidder&.user })
    end
  end

  def last_round_summary
    round_summaries.last
  end

  def winning_team
    team_one_score = team_total_score(1)
    team_two_score = team_total_score(2)
    return if [ team_one_score, team_two_score ].max < max_score
    if bidder_wins_double_finish? && [ team_one_score, team_two_score ].min >= max_score
      return round_scores.order(:number).last.bidder&.team
    end
    return if team_one_score == team_two_score

    team_one_score > team_two_score ? 1 : 2
  end

  def won_by_bidding?
    return false unless done? && bidder_wins_double_finish?

    winner = team_total_score(winning_team)
    loser = team_total_score(winning_team == 1 ? 2 : 1)
    loser >= max_score && winner <= loser
  end

  def standard_rules?
    slice(*RULES) == Game.new.slice(*RULES)
  end

  def rule_errors?
    RULES.any? { |rule| errors.include?(rule) }
  end

  private

  def other_humans(player)
    players.where.not(id: player.id).joins(:user).merge(User.humans)
  end

  def change_seat!(player, user)
    waiting = in_progress? && everyone_away?
    players.update_all(voted_to_end: false) if user.bot?
    player.update!(user:, missed_turns: 0, voted_to_end: false, voted_for_stand_in: false, last_seen_at: nil, cleared_move: 0, seen_move: moves.maximum(:number) || 0, read_message: messages.maximum(:id) || 0)
    forget_seats
    waiting || turn_player == player ? start_turn! : stand_in_if_agreed!
  end

  def hand_over_ownership!(player)
    heir = other_humans(player).includes(:user).max_by { |human| human.user.last_active_at || human.user.created_at }
    raise ArgumentError, "Nobody left to run the game" unless heir

    player.update!(owner: false)
    heir.update!(owner: true)
  end

  def announce_move
    broadcast_refresh
  rescue StandardError => error
    Rails.error.report(error, context: { game_id: id })
  end

  def seat_for!(user)
    players.find_by(user:) || raise(ArgumentError, "Not a player in this game")
  end

  def game_complete?
    winning_team.present?
  end

  def all_players_passed?
    bids.count == 4 && bids.where(amount: nil).count == 4
  end

  def bid_complete?
    return highest_bid.present? if bids.count == 4

    highest_bid&.amount == MAXIMUM_BID && !dealer_can_match?
  end

  def staying_together(seats, host)
    kept = seats.sort_by { |player| player.user == host ? 0 : 1 }.each_with_object([]) do |player, seated|
      next if player.user.suspended?

      seated << player unless Silence.blocked.between(player.user, seated.map(&:user_id)).exists?
    end
    seats & kept
  end

  def rejoin_rematch!(user)
    return rematch if rematch.players.exists?(user:)
    raise ArgumentError, "Blocked by or blocking someone at the table" if rematch.kept_apart_from?(user)

    rematch.players.create!(user:)
    rematch
  end

  def starting?
    will_save_change_to_status? && status == "bidding" && status_was == "pending"
  end

  def just_started_bidding?
    saved_change_to_status? && status == "bidding" && status_before_last_save == "pending"
  end

  def setup_bidding_phase!
    invitations.destroy_all
    assign_player_orders!
    deal_cards!
    PlayedHand.start!(self)
    Move.record!(self, :deal)
    start_turn!
  end

  def assign_player_orders!
    players.owner.sole.update!(dealer: true) if players.dealer.none?
    dealer_player = dealer
    dealer_player.update!(order: 1)

    opposite_team = dealer_player.team == 1 ? 2 : 1
    opposite_players = players.where(team: opposite_team).where.not(id: dealer_player.id).order(:id).to_a
    opposite_players[0].update!(order: 2)
    opposite_players[1].update!(order: 4)

    teammate = players.where(team: dealer_player.team).where.not(id: dealer_player.id).sole
    teammate.update!(order: 3)
  end

  def startable
    unless players.count == 4 && status_was == "pending"
      errors.add(:status, :invalid)
      return
    end

    unless players.all? { |p| p.team.present? }
      errors.add(:status, :teams_not_assigned)
      return
    end

    unless teams_balanced?
      errors.add(:status, :teams_not_balanced)
    end
  end

  def generate_game_code
    self.game_code = loop do
      code = SecureRandom.alphanumeric(6, chars: CODE_CHARACTERS)
      break code unless Game.exists?(game_code: code)
    end
  end

  def calculate_and_save_round_scores!
    round_number = current_round_number
    bid = highest_bid
    bidding_team = bid.player.team

    [ 1, 2 ].each do |team|
      points = team_round_points(team)
      score = team == bidding_team && points < bid.amount ? -bid.amount : points

      round_scores.create!(
        number: round_number,
        team: team,
        score: score,
        points_taken: points,
        bidder: bid.player,
        bid_amount: bid.amount
      )
    end
  end
end
