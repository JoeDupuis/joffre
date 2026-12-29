class Device
  NAMES = { "iPhone" => /iPhone/, "iPad" => /iPad/, "Android" => /Android/, "Mac" => /Macintosh/, "Windows" => /Windows/, "Chromebook" => /CrOS/, "Linux" => /Linux/ }.freeze
  BROWSERS = { "Messenger" => %r{FBAN/Messenger|MESSENGER|Orca-Android}, "Instagram" => /Instagram/, "Facebook" => /FBAN|FBAV|FB_IAB/, "Samsung Internet" => %r{SamsungBrowser/(\d+)}, "Edge" => %r{Edg\w*/(\d+)}, "Firefox" => %r{(?:Firefox|FxiOS)/(\d+)}, "Chrome" => %r{(?:Chrome|CriOS)/(\d+)}, "Safari" => %r{Version/([\d.]+).*Safari} }.freeze
  APP_VERSIONS = { "web view" => %r{Chrome/(\d+)}, "iOS" => %r{Version/([\d.]+)} }.freeze
  WITH_AN_APP = %w[ iPhone iPad Android ].freeze
  OPENED_IN = %w[ app browser ipad-app ipad-browser ].freeze
  MARK = %r{\AJoffre/(ipad-)?(app|browser) }

  def self.agent_of(request)
    opened_in = request.cookies["opened_in"]
    return request.user_agent if request.user_agent.blank? || OPENED_IN.exclude?(opened_in)

    "Joffre/#{opened_in} #{request.user_agent}"
  end

  def initialize(user_agent)
    @user_agent = user_agent.to_s
    @ipad, @opened_in = @user_agent.match(MARK)&.captures
  end

  def marked?
    @opened_in.present?
  end

  def name
    return "iPad" if @ipad

    NAMES.find { |_, pattern| pattern.match?(@user_agent) }&.first
  end

  def label
    WITH_AN_APP.include?(name) ? [ name, @opened_in ].compact.join(" ") : name
  end

  def kind
    return if name.nil?
    return "browser" if @opened_in == "browser" || WITH_AN_APP.exclude?(name)

    marked? ? "#{name} app" : "unknown"
  end

  def description
    [ label, version ].compact.join(", ").presence
  end

  private

  def version
    patterns = @opened_in == "app" ? APP_VERSIONS : BROWSERS
    patterns.each { |name, pattern| return [ name, $1 ].compact.join(" ") if @user_agent =~ pattern }
    nil
  end
end
