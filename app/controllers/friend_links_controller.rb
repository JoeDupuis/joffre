class FriendLinksController < ApplicationController
  include SharedLink

  def show
    owner = User.with_friend_link(params[:token])
    return redirect_to friendships_path, notice: t(".yours") if owner == Current.user
    return redirect_to person_path(owner), alert: t("friendships.create.blocked", name: owner.name) if owner && Current.user.blocks?(owner)
    return redirect_to friendships_path, alert: failure_message if owner.nil? || owner.blocks?(Current.user)

    already_friends = Current.user.friends_with?(owner)
    Current.user.befriend!(owner)
    redirect_to friendships_path, notice: t(already_friends ? ".already_friends" : "friendships.create.now_friends", name: owner.name)
  end

  def update
    Current.user.new_friend_link!
    redirect_to friendships_path, notice: success_message
  end

  private

  def link_preview
    owner = User.with_friend_link(params[:token])
    LinkPreview.new(:friend, sender: owner, name: owner.name) if owner
  end
end
