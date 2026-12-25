class FriendshipsController < ApplicationController
  rate_limit to: 10, within: 1.hour, only: :create, with: -> { redirect_to friendships_path, alert: t("friendships.create.rate_limited") }

  PLAYED_WITH_SHOWN = 10

  def index
    list_people
  end

  def create
    return befriend_player if params.dig(:friendship, :friend_id)

    @identifier = params.dig(:friendship, :friend_identifier).to_s.strip
    return refuse(t(".blank")) if @identifier.blank?

    target_user = User.by_email_or_code(@identifier).first
    return refuse(t(".not_found")) unless target_user
    return refuse(t(".yourself")) if target_user == Current.user
    return refuse(t("friend_links.show.already_friends", name: target_user.name)) if Current.user.friends_with?(target_user)

    if Current.user.blocks?(target_user)
      redirect_to person_path(target_user), alert: t(".blocked", name: target_user.name)
      return
    end

    @friendship = Current.user.invite(target_user)
    return refuse(t(".already_asked", name: target_user.name)) unless @friendship.persisted?

    redirect_to friendships_path, notice: request_notice(target_user)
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

  def list_people
    @friends = Current.user.all_friends.sort_by { |friend| friend.name.downcase }
    @sent_requests = Current.user.sent_friend_requests.includes(:friend)
    @received_requests = Current.user.received_friend_requests.includes(:user)
    @played_with = Current.user.played_with.limit(PLAYED_WITH_SHOWN)
  end

  def refuse(problem)
    @problem = problem
    list_people
    render :index, status: :unprocessable_entity
  end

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
