module RealBrowserHelper
  def open_in_browser_url(url)
    scheme, address = url.split("://", 2)
    "intent://#{address}#Intent;scheme=#{scheme};action=android.intent.action.VIEW;category=android.intent.category.BROWSABLE;end"
  end
end
