module EarlyNoticeHelper
  def early_notice?
    Current.user.early_notice_closed_at.nil? && Feature.on?(:early_notice, Current.user)
  end
end
