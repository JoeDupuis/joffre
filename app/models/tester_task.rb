class TesterTask < ApplicationRecord
  class Unavailable < StandardError; end

  URL = "https://api.anthropic.com/v1/claude_code/routines/trig_01GgkDhT5QarMN4ZKHMoU9b4/fire"
  KEY = /\Ask-ant-[\w-]+\z/
  VERSION = "2026-10-21"
  TROUBLE = [ SystemCallError, SocketError, IOError, Timeout::Error, OpenSSL::SSL::SSLError, Net::ProtocolError ].freeze

  validates :sealed_key, presence: true

  def self.current
    order(:id).last
  end

  def self.replace(key)
    transaction do
      task = new(key:)
      where.not(id: task.id).delete_all if task.save
      task
    end
  end

  def self.sealer
    @sealer ||= ActiveSupport::MessageEncryptor.new(Rails.application.key_generator.generate_key("tester task key", ActiveSupport::MessageEncryptor.key_len))
  end

  def key=(key)
    self.sealed_key = key.strip.match?(KEY) ? self.class.sealer.encrypt_and_sign(key.strip) : nil
  end

  def key
    self.class.sealer.decrypt_and_verify(sealed_key)
  end

  def start(testers)
    response = post({ text: testers.map(&:for_claude).to_json }.to_json)
    raise Unavailable, "Claude answered #{response.code}" unless response.is_a?(Net::HTTPSuccess)
  rescue *TROUBLE => error
    raise Unavailable, "Claude did not answer: #{error.class}"
  end

  private

  def post(body)
    uri = URI(URL)
    Net::HTTP.start(uri.host, 443, use_ssl: true, open_timeout: 5, read_timeout: 30) do |http|
      http.post(uri.path, body, "Authorization" => "Bearer #{key}", "anthropic-version" => VERSION, "Content-Type" => "application/json")
    end
  end
end
