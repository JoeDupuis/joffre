module People
  class BlocksController < ApplicationController
    include PersonScoped

    def create
      Current.user.silence!(@person, blocked: true)
      redirect_to back_to_person, notice: t(".success", name: @person.name)
    end

    def destroy
      Current.user.silences.where(other: @person).destroy_all
      redirect_to back_to_person, notice: t(".success", name: @person.name)
    end
  end
end
