class PeopleController < ApplicationController
  include PersonScoped

  def show
    @silence = Current.user.silences.find_by(other: @person)
  end
end
