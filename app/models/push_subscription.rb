class PushSubscription < ApplicationRecord
  PUSH_SERVICE_HOSTS = [
    "fcm.googleapis.com",
    "updates.push.services.mozilla.com",
    "push.apple.com",
    "notify.windows.com"
  ].freeze

  belongs_to :user
  belongs_to :session, optional: true

  validates :endpoint, :p256dh_key, :auth_key, presence: true
  validates :endpoint, uniqueness: true
  validate :endpoint_is_a_push_service

  def self.vapid
    Rails.configuration.x.vapid
  end

  def self.enabled?
    vapid.public_key.present? && vapid.private_key.present?
  end

  def deliver(title:, body:, path:, tag:)
    WebPush.payload_send(
      message: { title:, options: { body:, tag:, renotify: true, icon: "/icon.png", data: { path: } } }.to_json,
      endpoint:,
      p256dh: p256dh_key,
      auth: auth_key,
      vapid: { subject: self.class.vapid.subject, public_key: self.class.vapid.public_key, private_key: self.class.vapid.private_key },
      ttl: 1.day.to_i,
      urgency: "high"
    )
    true
  rescue WebPush::ExpiredSubscription, WebPush::InvalidSubscription
    destroy
    false
  end

  private

  def endpoint_is_a_push_service
    uri = URI.parse(endpoint.to_s)
    host = uri.host.to_s.downcase
    trusted = uri.is_a?(URI::HTTPS) && PUSH_SERVICE_HOSTS.any? { |allowed| host == allowed || host.end_with?(".#{allowed}") }
    errors.add(:endpoint, :invalid) unless trusted
  rescue URI::InvalidURIError
    errors.add(:endpoint, :invalid)
  end
end
