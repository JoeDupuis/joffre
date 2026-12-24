module People
  class BlocksController < ApplicationController
    include PersonScoped

    def create
      Current.user.silence!(@person, blocked: true)
      redirect_to back_to_person, notice: t(".success", name: @person.name)
    end

    def destroy
      Current.user.silences.where(other: @person).destroy_all
      redirect_to settings_or_person, notice: t(".success", name: @person.name)
    end

    private

    def settings_or_person
      Current.user.people_met.exists?(@person.id) ? back_to_person : settings_path
    end
  end
end
