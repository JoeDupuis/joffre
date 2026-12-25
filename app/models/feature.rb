class Feature < ApplicationRecord
  NAMES = %w[glasses_cards christmas_hats christmas_presents all_in_bot bot_banter]
  TIME_ZONE = "America/Vancouver"

  has_many :memberships, class_name: "FeatureMembership", dependent: :destroy
  has_many :users, through: :memberships

  validates :name, inclusion: { in: NAMES }, uniqueness: true

  def self.on?(name, user = nil)
    find_by(name:)&.on_for?(user) || false
  end

  def self.named(name)
    raise ActiveRecord::RecordNotFound unless NAMES.include?(name)

    find_or_create_by!(name:)
  end

  def on_for?(user)
    return false if over?

    everyone? || (user.present? && memberships.exists?(user:))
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

  def add(people)
    transaction do
      end_on(nil) if over?
      people.count { |user| memberships.create_or_find_by!(user:).previously_new_record? }
    end
  end
end
