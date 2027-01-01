class User < ApplicationRecord
  PASSWORD_MINIMUM = 8
  GONE_AFTER = 7.days
  ONLINE_WINDOW = 70.seconds
  DEFAULT_TIME_ZONE = "America/Toronto"
  TIME_ZONES = %w[
    America/St_Johns
    America/Halifax
    America/Toronto
    America/Winnipeg
    America/Regina
    America/Edmonton
    America/Vancouver
    America/Los_Angeles
    Europe/Paris
  ].freeze
  has_secure_password validations: false
  has_many :sessions, dependent: :destroy
  has_many :passkeys, dependent: :destroy
  has_one :photo, dependent: :destroy
  has_one :sign_in_link, dependent: :destroy
  has_one :android_tester, dependent: :destroy
  has_many :push_subscriptions, dependent: :destroy
  has_many :players, dependent: :destroy
  has_many :games, through: :players
  has_many :messages, dependent: :destroy
  has_many :played_moves, dependent: :nullify
  has_many :invitations, dependent: :destroy
  has_many :comment_replies, dependent: :destroy
  has_many :written_comment_replies, class_name: "CommentReply", foreign_key: :author_id, dependent: :destroy
  has_many :sent_invitations, class_name: "Invitation", foreign_key: :inviter_id, dependent: :destroy
  has_many :friendships, dependent: :destroy
  has_many :friends, -> { where(friendships: { pending: false }) }, through: :friendships
  has_many :inverse_friendships, class_name: "Friendship", foreign_key: "friend_id", dependent: :destroy
  has_many :inverse_friends, -> { where(friendships: { pending: false }) }, through: :inverse_friendships, source: :user
  has_many :sent_friend_requests, -> { pending }, class_name: "Friendship", foreign_key: "user_id"
  has_many :silences, dependent: :destroy
  has_many :inverse_silences, class_name: "Silence", foreign_key: :other_id, dependent: :destroy
  has_many :feature_memberships, dependent: :destroy
  has_many :group_memberships, dependent: :destroy
  has_many :groups, through: :group_memberships

  NAME_LIMIT = 50

  normalizes :email_address, with: ->(e) { e.strip.downcase }
  normalizes :name, with: ->(name) { PlayerNames.clean(name) }

  validates :name, presence: true
  validates :name, length: { maximum: NAME_LIMIT }, if: :name_changed?
  validate :name_is_decent, if: :name_changed?
  validates :email_address, presence: true, uniqueness: true, format: { with: URI::MailTo::EMAIL_REGEXP }
  validates :password, length: { minimum: PASSWORD_MINIMUM }, confirmation: true, allow_nil: true
  validate :password_fits_bcrypt
  validates :locale, inclusion: { in: I18n.available_locales.map(&:to_s) }, allow_nil: true
  validates :time_zone, inclusion: { in: TIME_ZONES }

  before_create :generate_user_code
  after_update :cancel_sign_in_links, if: -> { saved_change_to_password_digest? || saved_change_to_email_address? }

  after_commit :look_up_gravatar, on: %i[ create update ], if: :saved_change_to_email_address?

  scope :bots, -> { where(bot: true) }
  scope :humans, -> { where(bot: false) }
  scope :suspended, -> { where.not(suspended_at: nil) }
  scope :welcome, -> { humans.where(suspended_at: nil) }
  scope :by_email_or_code, ->(identifier) {
    welcome.merge(where(email_address: identifier).or(where(user_code: identifier.upcase)))
  }

  def self.with_friend_link(token)
    welcome.find_by(friend_link_token: token) if token.present?
  end

  def active!
    update_columns(last_active_at: Time.current) if last_active_at.nil? || last_active_at < 1.hour.ago
  end

  def here!
    update_columns(last_here_at: Time.current)
  end

  def online?
    last_here_at.present? && last_here_at > ONLINE_WINDOW.ago
  end

  def online_friend_ids
    accepted = Friendship.accepted
    User.welcome.where(last_here_at: ONLINE_WINDOW.ago..)
      .and(User.where(id: accepted.where(user: self).select(:friend_id)).or(User.where(id: accepted.where(friend: self).select(:user_id))))
      .ids
  end

  def friends_online_first
    all_friends.sort_by { |friend| [ friend.online? ? 0 : 1, friend.name.downcase ] }
  end

  def forget_android!
    transaction do
      android_tester&.destroy!
      update_columns(android_app_opened_at: nil)
    end
  end

  def passkey_handle!
    passkey_handle || with_lock { passkey_handle || WebAuthn.generate_user_handle.tap { |handle| update_columns(passkey_handle: handle) } }
  end

  def friend_link_token!
    friend_link_token || with_lock { friend_link_token || new_friend_link! }
  end

  def new_friend_link!
    SecureRandom.base58(12).tap { |token| update_columns(friend_link_token: token) }
  end

  def self.with_error_key(key)
    find_by(admin: true, error_key_digest: Digest::SHA256.hexdigest(key)) if key.present?
  end

  def new_error_key!
    SecureRandom.base58(40).tap { |key| update!(error_key_digest: Digest::SHA256.hexdigest(key)) }
  end

  def devices
    known = [ *sessions, *passkeys, *push_subscriptions ].sort_by(&:updated_at).reverse.map { |sign_in| Device.new(sign_in.user_agent) }
    told_apart = known.select(&:marked?).map(&:name)
    known.reject { |device| !device.marked? && told_apart.include?(device.name) }.filter_map(&:label).uniq
  end

  def suspended?
    suspended_at.present?
  end

  def gone?
    (last_active_at || created_at) < GONE_AFTER.ago
  end

  def owned_games
    games.merge(Player.owner)
  end

  def listed_games
    games.merge(Player.where(hidden: false)).includes(:round_scores, players: :user).order(created_at: :desc)
  end

  def finished_games
    listed_games.finished.reorder(updated_at: :desc, id: :desc)
  end

  def all_friends
    (friends + inverse_friends).uniq.reject(&:suspended?)
  end

  def public_game
    games.for_everyone.where(status: [ :pending, :bidding, :playing ]).order("players.id").last
  end

  def received_friend_requests
    Friendship.pending.where(friend: self).where.not(user_id: blocked_ids).where.not(user_id: User.suspended.select(:id))
  end

  def silenced_ids
    silences.pluck(:other_id)
  end

  def blocks?(person)
    silences.blocked.exists?(other: person)
  end

  def silence!(person, blocked: false)
    silence = silences.find_or_create_by!(other: person) { |new_silence| new_silence.blocked = blocked }
    silence.update!(blocked: true) if blocked && !silence.blocked?
    silence
  end

  def people_met
    known = [
      Player.where(game_id: players.select(:game_id)).select(:user_id),
      friendships.select(:friend_id),
      inverse_friendships.select(:user_id),
      Message.where(game_id: players.select(:game_id)).select(:user_id),
      silences.select(:other_id)
    ]
    User.humans.where.not(id:).and(known.map { |ids| User.where(id: ids) }.reduce(:or))
  end

  def invitations_to_answer
    invitations.answerable.includes(:inviter, game: { players: :user }).order(:updated_at)
  end

  def played_with
    User.welcome.joins(players: :game)
      .where(games: { id: games.where.not(status: :pending).select(:id) })
      .where.not(id: [ id, *blocked_ids, *Friendship.involving(self).map { |friendship| friendship.other(self) } ])
      .group(:id).order(Arel.sql("MAX(games.updated_at) DESC"))
  end

  def invite(invitee)
    raise ArgumentError, "Blocked by the inviter" if blocks?(invitee)

    request = received_friend_requests.find_by(user: invitee)
    return request.tap(&:accept!) if request

    friendship = friendships.build(friend: invitee, pending: true)
    friendship.save
    friendship
  end

  def friends_with?(person)
    Friendship.accepted.involving(self).merge(Friendship.involving(person)).exists?
  end

  def befriend!(person)
    transaction { Friendship.find_or_create_by!(user: person, friend: self).accept! }
  end

  def notification_locale
    I18n.locale_available?(locale) ? locale : I18n.default_locale
  end

  def push(**notification, &written)
    return false if suspended?

    delivered = push_subscriptions.to_a.count do |subscription|
      subscription.deliver(**(written ? I18n.with_locale(subscription.language, &written) : notification))
    rescue StandardError => error
      Rails.error.report(error, context: { push_subscription_id: subscription.id })
      false
    end
    delivered.positive?
  end

  private

  def blocked_ids
    silences.blocked.select(:other_id)
  end

  def name_is_decent
    errors.add(:name, :bad_words) if BadWords.in_name?(name.to_s)
  end

  def look_up_gravatar
    Photo.forget_gravatar(self)
    GravatarJob.perform_later(self) if Gravatar.enabled? && !bot?
  end

  def cancel_sign_in_links
    SignInLink.cancel_for(self)
  end

  def password_fits_bcrypt
    errors.add(:password, :password_too_long) if password.present? && password.bytesize > ActiveModel::SecurePassword::MAX_PASSWORD_LENGTH_ALLOWED
  end

  def generate_user_code
    self.user_code = loop do
      code = SecureRandom.alphanumeric(8).upcase
      break code unless User.exists?(user_code: code)
    end
  end
end
