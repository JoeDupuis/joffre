class FriendshipsController < ApplicationController
  rate_limit to: 10, within: 1.hour, only: :create, with: -> { redirect_to new_friendship_path, alert: t("friendships.create.rate_limited") }

  PLAYED_WITH_SHOWN = 10

  def index
    @friends = Current.user.all_friends
    @friendships = Friendship.accepted.involving(Current.user).index_by { |friendship| friendship.other(Current.user) }
    @sent_requests = Current.user.sent_friend_requests
    @received_requests = Current.user.received_friend_requests
    @played_with = Current.user.played_with.limit(PLAYED_WITH_SHOWN)
  end

  def new
    @friendship = Friendship.new
  end

  def create
    return befriend_player if params.dig(:friendship, :friend_id)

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

    if Current.user.blocks?(target_user)
      redirect_to person_path(target_user), alert: t(".blocked", name: target_user.name)
      return
    end

    @friendship = Current.user.invite(target_user)

    if @friendship.is_a?(Friendship) && @friendship.persisted?
      redirect_to friendships_path, notice: request_notice(target_user)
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
    Current.user.new_friend_link! unless @friendship.pending?
    redirect_to friendships_path, notice: @friendship.pending? ? success_message : t(".removed")
  end

  private

  def befriend_player
    player = Current.user.played_with.find_by(id: params.dig(:friendship, :friend_id))
    return redirect_back_or_to friendships_path, alert: t(".not_played_with") unless player

    @friendship = Current.user.invite(player)
    redirect_back_or_to friendships_path, notice: request_notice(player)
  end

  def request_notice(user)
    t(@friendship.pending? ? ".success" : ".now_friends", name: user.name)
  end
end
