module AndroidInvitationHelper
  INSIDE_AN_APP = /; wv\)|FBAN|FBAV|FB_IAB|Instagram/

  def awaiting_android_app?
    Current.user.android_app_opened_at.nil? && Passkey.device_name(request.user_agent) == "Android"
  end

  def android_card
    return if !AndroidTester.open_to?(Current.user) || !awaiting_android_app? || INSIDE_AN_APP.match?(request.user_agent)

    tester = Current.user.android_tester
    return tester.added? ? "ready" : "waiting" if tester

    "invitation" if cookies[:android_invited].blank? && AndroidTester.room?
  end
end
