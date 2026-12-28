class Message < ApplicationRecord
  PHRASES = %w[ hello nice oops thanks still_there one_minute good_game ].freeze
  BODY_LIMIT = 300
  SHOWN = 200
  FRESH_FOR = 1.minute

  belongs_to :game
  belongs_to :user

  normalizes :body, with: ->(body) { PlayerNames.clean(body) }

  validates :body, length: { maximum: BODY_LIMIT }
  validates :body, presence: true, unless: :phrase
  validates :body, absence: true, if: :phrase
  validates :body, absence: true, if: -> { game&.public? }
  validates :phrase, inclusion: { in: ->(message) { message.user&.bot? ? Bot::Banter::LINES : PHRASES | QuickReplies::ALL } }, allow_nil: true

  before_create :remember_hand
  after_create_commit :tell_the_table

  scope :from_bots, -> { where(user_id: User.bots) }
  scope :from_people, -> { where.not(user_id: User.bots) }
  scope :unread_by, ->(user) {
    from_people
      .joins(game: :players)
      .where(players: { user_id: user.id })
      .where("messages.id > players.read_message")
      .where.not(user_id: [ user.id, *user.silenced_ids ])
  }

  def text_for(reader)
    return I18n.t("games.messages.phrases.#{phrase}") if phrase

    reader.hide_bad_words? ? BadWords.hide(body) : body
  end

  def emoji?
    QuickReplies::EMOJIS.include?(phrase)
  end

  def fresh?
    created_at > FRESH_FOR.ago
  end

  private

  def remember_hand
    self.hand_number ||= game.current_round_number if game.in_progress?
  end

  def tell_the_table
    Turbo::StreamsChannel.broadcast_action_to(game, action: :talk)
    return if user.bot?

    game.users.humans.where.not(id: user_id).each { |member| broadcast_refresh_later_to(member, :games) }
  rescue StandardError => error
    Rails.error.report(error, context: { game_id: })
  end
end
