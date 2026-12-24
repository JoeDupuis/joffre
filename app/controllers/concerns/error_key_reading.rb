module ErrorKeyReading
  extend ActiveSupport::Concern

  class_methods do
    def readable_with_error_key(only:, **options)
      reading = -> { action_name.in?(only.map(&:to_s)) && (options[:format].nil? || request.format.symbol == options[:format]) && error_key? }
      skip_before_action :require_authentication, if: reading
      skip_before_action :require_admin, if: reading
    end
  end

  private

  def error_key?
    @error_key ||= authenticate_with_http_token { |key, _| User.with_error_key(key).present? }
  end
end
