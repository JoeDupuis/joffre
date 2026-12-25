module ChosenPlayers
  extend ActiveSupport::Concern

  included do
    has_many :users, through: :memberships
  end

  def add(people)
    transaction do
      people.count { |user| memberships.create_or_find_by!(user:).previously_new_record? }
    end
  end

  def remove(people)
    memberships.where(user: people).destroy_all.size
  end
end
