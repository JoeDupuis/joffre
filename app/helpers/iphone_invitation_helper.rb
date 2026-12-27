module IphoneInvitationHelper
  IPHONE = /iPhone|iPad|iPod/
  MAYBE_IPAD = /Macintosh/

  def iphone_card?
    Regexp.union(IPHONE, MAYBE_IPAD).match?(request.user_agent) && app_store_open? && (authenticated? ? cookies[:iphone_invited].blank? : on_the_way_home?)
  end

  def store_links?
    app_store_open? && on_the_way_home? && !surely_iphone?
  end

  def surely_iphone?
    IPHONE.match?(request.user_agent)
  end

  private

  def app_store_open?
    [ nil, "CA" ].include?(request.headers["CF-IPCountry"])
  end

  def on_the_way_home?
    [ nil, root_path ].include?(place_to_return_to&.split("?")&.first)
  end
end
