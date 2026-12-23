class FriendshipsController < ApplicationController
  rate_limit to: 10, within: 1.hour, only: :create, with: -> { redirect_to new_friendship_path, alert: t("friendships.create.rate_limited") }

  def index
    @friends = Current.user.all_friends
    @friendships = Friendship.accepted.involving(Current.user).index_by { |friendship| friendship.other(Current.user) }
    @sent_requests = Current.user.sent_friend_requests
    @received_requests = Current.user.received_friend_requests
  end

  def new
    @friendship = Friendship.new
  end

  def create
    identifier = params.dig(:friendship, :friend_identifier)&.strip

    unless identifier.present?
      redirect_to new_friendship_path, alert: t(".blank")
      return
    end

    target_user = User.by_email_or_code(identifier).first

    unless target_user
      redirect_to new_friendship_path, alert: t(".not_found")
      return
    end

    @friendship = Current.user.invite(target_user)

    if @friendship.is_a?(Friendship) && @friendship.persisted?
      redirect_to friendships_path, notice: t(".success", name: target_user.name)
    else
      @friendship = Friendship.new(friend_identifier: identifier) if @friendship.is_a?(FalseClass)
      render :new, status: :unprocessable_entity
    end
  end

  def update
    @friendship = Current.user.received_friend_requests.find(params[:id])
    @friendship.accept!
    redirect_to friendships_path, notice: t(".success", name: @friendship.user.name)
  end

  def destroy
    @friendship = Friendship.involving(Current.user).find(params[:id])
    @friendship.remove!
    redirect_to friendships_path, notice: @friendship.pending? ? success_message : t(".removed")
  end
end
