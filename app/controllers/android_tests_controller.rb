class AndroidTestsController < ApplicationController
  rate_limit to: 5, within: 1.day, by: -> { Current.user.id }, only: :create, with: -> { redirect_to root_path, alert: t("rate_limited") }
  before_action :require_open_test, :set_tester

  def new
    @tester.email_address ||= Current.user.email_address
  end

  def create
    if @tester.update(params.expect(android_tester: [ :email_address ]))
      redirect_to root_path, notice: success_message
    else
      render :new, status: :unprocessable_entity
    end
  rescue ActiveRecord::RecordNotUnique
    redirect_to new_android_test_path
  end

  private

  def require_open_test
    redirect_to root_path, alert: t("android_tests.closed") unless AndroidTester.open_to?(Current.user)
  end

  def set_tester
    @tester = Current.user.android_tester || AndroidTester.new(user: Current.user)
    redirect_to root_path, alert: t("android_tests.full") unless @tester.persisted? || AndroidTester.room?
  end
end
