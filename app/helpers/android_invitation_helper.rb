module AndroidInvitationHelper
  def awaiting_android_app?
    Current.user.android_app_opened_at.nil? && Passkey.device_name(request.user_agent) == "Android"
  end

  def android_card
    return unless AndroidTester.open? && awaiting_android_app?

    tester = Current.user.android_tester
    return tester.added? ? "ready" : "waiting" if tester

    "invitation" if cookies[:android_invited].blank? && AndroidTester.room?
  end
end
