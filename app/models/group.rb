class Group < ApplicationRecord
  NAME_LIMIT = 40

  has_many :memberships, class_name: "GroupMembership", dependent: :destroy
  has_many :feature_groups, dependent: :destroy
  has_many :features, through: :feature_groups
  include ChosenPlayers

  normalizes :name, with: ->(name) { name.squish }

  validates :name, presence: true, length: { maximum: NAME_LIMIT }, uniqueness: { case_sensitive: false }

  scope :by_name, -> { order(:name) }
end
