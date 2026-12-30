module VisitPlace
  LIMIT = 100

  def self.of(request)
    city, region = %w[ CF-IPCity CF-Region ].map { |header| clean(request.headers[header]) }
    city ? { city:, region: } : {}
  end

  def self.clean(name)
    name.to_s.dup.force_encoding(Encoding::UTF_8).scrub("").squish.first(LIMIT).presence
  end
  private_class_method :clean
end
