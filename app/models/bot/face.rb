module Bot::Face
  PICTURES = Bot::NAMES.index_with { |name| "bots/#{name.delete_suffix(" Bot").parameterize}.svg" }.freeze

  def self.picture(user)
    PICTURES[user.name] if user.bot?
  end

  def self.name(user)
    picture(user) ? user.name.delete_suffix(" Bot") : user.name
  end
end
