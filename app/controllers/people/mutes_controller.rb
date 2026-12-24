module People
  class MutesController < ApplicationController
    include PersonScoped

    def create
      Current.user.silence!(@person)
      redirect_to back_to_person, notice: t(".success", name: @person.name)
    end

    def destroy
      Current.user.silences.where(other: @person, blocked: false).destroy_all
      redirect_back_or_to back_to_person, notice: t(".success", name: @person.name)
    end
  end
end
