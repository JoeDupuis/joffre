class TableTalk
  attr_reader :game, :you

  def initialize(game, you)
    @game = game
    @you = you
  end

  def open?
    game.users.humans.where.not(id: you.user_id).exists? || messages.exists?
  end

  def messages_after(id)
    messages.where("messages.id > ?", id).where.not(user_id: silenced_ids).includes(:user).order(id: :desc).limit(Message::SHOWN).reverse
  end

  def silenced_ids
    @silenced_ids ||= you.user.silenced_ids
  end

  def yours?(message)
    message.user_id == you.user_id
  end

  def teammate?(message)
    player = players[message.user_id]
    you.team.present? && player&.team == you.team
  end

  def position(message)
    player = players[message.user_id]
    seats.position_of(player) if player && !game.pending?
  end

  def names
    @names ||= PlayerNames.new(players.values.map(&:user) + User.where(id: game.messages.select(:user_id)) - [ you.user ], faces: true)
  end

  private

  def messages
    game.public? ? game.messages.from_people : game.messages.from_people.or(game.messages.where.not(phrase: Bot::Banter.unheard_by(you.user)))
  end

  def players
    @players ||= game.players.includes(:user).index_by(&:user_id)
  end

  def seats
    @seats ||= GameTable.new(game, you)
  end
end
