class AndroidTester < ApplicationRecord
  LINK = "https://play.google.com/apps/testing/ca.joffre.app"
  LIMIT = 1900
  ADDRESS = /\A[a-z0-9][a-z0-9._+-]{0,63}@[a-z0-9-]+(?:\.[a-z0-9-]+)*\.[a-z]{2,}\z/
  ASKED_AGAIN = 3.hours
  FORGOTTEN = 1.day

  belongs_to :user

  normalizes :email_address, with: ->(address) { address.strip.downcase }

  validates :email_address, presence: true, length: { maximum: 254 }, format: { with: ADDRESS }

  before_update -> { self.added_at = self.asked_at = nil }, if: :email_address_changed?
  after_save_commit -> { AddAndroidTestersJob.perform_later }, if: :saved_change_to_email_address?

  generates_token_for(:adding, expires_in: 2.days) { [ email_address, added_at ] }

  scope :waiting_first, -> { includes(:user).order(Arel.sql("added_at IS NOT NULL"), :updated_at) }

  scope :to_ask, -> { where(added_at: nil).merge(where(asked_at: nil).or(where(asked_at: ..ASKED_AGAIN.ago))) }
  scope :forgotten, -> { where(added_at: nil, updated_at: ..FORGOTTEN.ago) }

  def self.asked(testers)
    testers.each { |tester| where(id: tester.id, email_address: tester.email_address).update_all(asked_at: Time.current) }
  end

  def self.open_to?(user)
    Feature.on?(:android_test, user)
  end

  def self.invited
    feature = Feature.find_by(name: "android_test")
    return none if feature.nil? || feature.over?

    feature.everyone? ? all : where(user_id: feature.chosen_ids)
  end

  def self.ask_everyone_waiting
    where(added_at: nil).update_all(asked_at: nil, updated_at: Time.current)
    AddAndroidTestersJob.perform_later
  end

  def self.room?
    count < LIMIT
  end

  def added?
    added_at.present?
  end

  def for_claude
    link = Rails.application.routes.url_helpers.android_addition_url(token: generate_token_for(:adding), **Rails.configuration.action_mailer.default_url_options)
    { address: email_address, link: }
  end

  def add!(address)
    return false unless self.class.open_to?(user)

    current = with_lock { email_address == address && update!(added_at: added_at || Time.current) }
    AndroidTesterMailer.welcome(user, address).deliver_later if current
    current
  end
end
