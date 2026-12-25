class PeopleController < ApplicationController
  include PersonScoped

  def show
    @silence = Current.user.silences.find_by(other: @person)
    @friendship = Friendship.accepted.involving(Current.user).merge(Friendship.involving(@person)).first
  end
end
