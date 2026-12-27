class IphoneApp
  STORE_ID = "6851938980"
  STORE_LINK = "https://apps.apple.com/ca/app/id#{STORE_ID}"
  PATHS = %w[ /join/* /games/* /sign-in /email-change /passwords/* ].freeze

  class << self
    def links
      { applinks: { details: [ { appIDs: [ "#{team}.#{ApplePush::APP}" ], components: PATHS.map { |path| { "/": path } } } ] } }
    end

    def known?
      team.present?
    end

    def link_for(url)
      host = Rails.configuration.x.old_host
      place = URI(url)
      return unless host && known? && PATHS.any? { |path| File.fnmatch(path, place.path) }

      place.host = host
      place.to_s
    rescue URI::InvalidURIError
      nil
    end

    private

    def team
      Rails.configuration.x.apple_push.team_id
    end
  end
end
