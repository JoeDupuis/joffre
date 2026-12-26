class Feature < ApplicationRecord
  NAMES = %w[glasses_cards christmas_hats christmas_presents all_in_bot bot_banter odd_bot early_notice android_test]
  TIME_ZONE = "America/Vancouver"

  has_many :memberships, class_name: "FeatureMembership", dependent: :destroy
  has_many :feature_groups, dependent: :destroy
  has_many :groups, through: :feature_groups
  include ChosenPlayers

  after_save_commit -> { AddAndroidTestersJob.perform_later }, if: -> { name == "android_test" && saved_change_to_everyone? && everyone? }

  validates :name, inclusion: { in: NAMES }, uniqueness: true

  def self.on?(name, user = nil)
    find_by(name:)&.on_for?(user) || false
  end

  def self.named(name)
    raise ActiveRecord::RecordNotFound unless NAMES.include?(name)

    find_or_create_by!(name:)
  end

  def self.every
    (NAMES - pluck(:name)).each { |name| named(name) }
    where(name: NAMES).includes(:memberships, groups: :memberships).sort_by { |feature| NAMES.index(feature.name) }
  end

  def on_for?(user)
    return false if over?

    everyone? || (user.present? && (memberships.exists?(user:) || chosen_by_group.exists?(user:)))
  end

  def chosen_by_group
    GroupMembership.where(group_id: feature_groups.select(:group_id))
  end

  def chosen_ids
    [ self, *groups ].flat_map { |chosen| chosen.memberships.map(&:user_id) }.uniq
  end

  def over?
    ends_on.present? && Time.current.in_time_zone(TIME_ZONE).to_date > ends_on
  end

  def switch(on)
    update!(everyone: on, ends_on: on && over? ? nil : ends_on)
  end

  def end_on(date)
    update!(ends_on: date, everyone: everyone? && !over?)
  end
end
