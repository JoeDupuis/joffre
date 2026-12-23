class Player < ApplicationRecord
  belongs_to :user
  belongs_to :game
  broadcasts_refreshes_to :game
  has_many :cards, dependent: :destroy
  has_many :bids, dependent: :destroy
  has_many :tricks_won, class_name: "Trick", foreign_key: :winner_id, dependent: :nullify
  has_many :bid_round_scores, class_name: "RoundScore", foreign_key: :bidder_id, dependent: :nullify

  PRESENCE_WINDOW = 20.seconds
  GONE_AFTER = 7.days

  attr_accessor :password, :invited

  validates :user_id, uniqueness: { scope: :game_id, message: :already_joined }
  validates :game, presence: { message: :invalid_code }
  validates :team, inclusion: { in: [ 1, 2 ], allow_nil: true }
  validates :dealer, uniqueness: { scope: :game_id, if: :dealer?, message: :dealer_taken }
  validate :game_not_full, on: :create
  validate :correct_password, on: :create, unless: -> { owner? || invited }
  validate :game_not_started, on: :create

  before_create :assign_team
  after_commit :refresh_game_lists, if: -> { destroyed? || saved_change_to_user_id? }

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

  def gone?
    (last_seen_at || updated_at) < GONE_AFTER.ago
  end

  def seen!
    update_columns(last_seen_at: Time.current)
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

  def refresh_game_lists
    User.where(id: [ user_id, user_id_previously_was ].compact.uniq).each { |member| broadcast_refresh_later_to(member, :games) }
  end

  def assign_team
    return if game.nil? || team

    self.team = game.players.team_one.count < 2 ? 1 : 2
  end

  def game_not_full
    return unless game

    errors.add(:game, :full) if game.players.count >= 4
  end

  def correct_password
    return unless game
    return if game.authenticate_for_join(password)

    errors.add(:password, :invalid)
  end

  def game_not_started
    return unless game

    errors.add(:game, :started) unless game.pending?
  end
end
