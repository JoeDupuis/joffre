class SuspendedAccountsController < ApplicationController
  allow_suspended_access

  def show
    redirect_to root_path unless Current.user.suspended?
  end
end
