class IphoneInvitationsController < ApplicationController
  def destroy
    cookies[:iphone_invited] = { value: "1", expires: 1.year, httponly: true, same_site: :lax }
    redirect_to root_path, status: :see_other
  end
end
