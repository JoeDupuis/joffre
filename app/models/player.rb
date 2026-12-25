class Player < ApplicationRecord
  belongs_to :user
  belongs_to :game
  broadcasts_refreshes_to :game
  has_many :cards, dependent: :destroy
  has_many :moves, dependent: :nullify
  has_many :bids, dependent: :destroy
  has_many :tricks_won, class_name: "Trick", foreign_key: :winner_id, dependent: :nullify
  has_many :bid_round_scores, class_name: "RoundScore", foreign_key: :bidder_id, dependent: :nullify

  PRESENCE_WINDOW = 20.seconds
  AWAY_AFTER = 2

  validates :user_id, uniqueness: { scope: :game_id, message: :already_joined }
  validates :game, presence: { message: :invalid_code }
  validates :team, inclusion: { in: [ 1, 2 ], allow_nil: true }
  validates :dealer, uniqueness: { scope: :game_id, if: :dealer?, message: :dealer_taken }
  validate :game_not_full, on: :create
  validate :game_not_started, on: :create
  validate :not_blocked_at_the_table, on: :create

  before_create :assign_team
  after_create :use_up_invitation
  after_save :send_odd_bot_away, if: -> { saved_change_to_user_id? && !user.bot? && !game.public? && !bots_settled_later }
  after_destroy :withdraw_sent_invitations
  after_commit :refresh_game_lists, if: -> { destroyed? || saved_change_to_user_id? }
  after_commit :refresh_public_tables, if: -> { game&.public? && (destroyed? || saved_change_to_user_id?) }
  after_commit :leave_call, on: %i[ update destroy ], if: -> { destroyed? || saved_change_to_user_id? }
  after_update_commit :refresh_chat, if: :saved_change_to_user_id?

  attr_accessor :bots_settled_later

  enum :bots_answer, { proposed: 0, agreed: 1 }

  scope :unanswered, -> { where(bots_answer: nil) }
  scope :owner, -> { where(owner: true) }
  scope :dealer, -> { where(dealer: true) }
  scope :team_one, -> { where(team: 1) }
  scope :team_two, -> { where(team: 2) }

  def is_current_bidder?
    game.current_bidder == self
  end

  def watching?
    last_seen_at.present? && last_seen_at > PRESENCE_WINDOW.ago
  end

  def away?
    missed_turns >= AWAY_AFTER
  end

  def seen!
    update_columns(last_seen_at: Time.current)
  end

  def still_waiting!
    update_columns(waiting_at: Time.current)
  end

  def saw!(move:, cleared: 0)
    latest = game.moves.maximum(:number).to_i
    changed = { seen_move: move, cleared_move: cleared }.sum do |column, number|
      number = [ number, latest ].min
      self.class.where(id:, column => ...number).update_all(column => number)
    end
    tell_your_screens if changed.positive?
  end

  def read_messages!(id)
    id = [ id, game.messages.maximum(:id).to_i ].min
    changed = self.class.where(id: self.id, read_message: ...id).update_all(read_message: id)
    return unless changed.positive?

    Turbo::StreamsChannel.broadcast_action_to(self, :sightings, action: :talk)
    broadcast_refresh_later_to(user, :games)
  end

  def active?
    game.active_player == self
  end

  def playable_cards
    return cards.in_hand unless game.playing?
    return cards.none unless active?

    game.current_trick.playable_cards(self)
  end

  private

  def tell_your_screens
    reload
    Turbo::StreamsChannel.broadcast_action_to(self, :sightings, action: :seen, attributes: { move: seen_move, cleared: cleared_move })
  end

  def send_odd_bot_away
    Bot.send_odd_away(Game.find(game_id))
  end

  def refresh_public_tables
    broadcast_refresh_later_to(:public_tables)
  end

  def leave_call
    CallChannel.remove(game_id, destroyed? ? user_id : user_id_previously_was)
  end

  def refresh_chat
    Turbo::StreamsChannel.broadcast_action_to(game, action: :talk)
  end

  def refresh_game_lists
    invitees = Invitation.pending.where(game_id:).pluck(:user_id)
    User.where(id: [ user_id, user_id_previously_was, *invitees ].compact.uniq).each { |member| broadcast_refresh_later_to(member, :games) }
  end

  def use_up_invitation
    game.invitations.where(user:).destroy_all
  end

  def withdraw_sent_invitations
    Invitation.where(game_id:, inviter_id: user_id).destroy_all
  end

  def assign_team
    return if game.nil? || team

    self.team = game.seating.team_for(user)
  end

  def game_not_full
    return unless game

    errors.add(:game, :full) if game.players.count >= 4
  end

  def not_blocked_at_the_table
    return unless game && user

    errors.add(:game, :closed_to_you) if Silence.blocked.exists?(user_id: game.players.select(:user_id), other_id: user_id)
  end

  def game_not_started
    return unless game

    errors.add(:game, :started) unless game.pending?
  end
end
