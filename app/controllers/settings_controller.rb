class SettingsController < ApplicationController
  def show
    @silences = Current.user.silences.includes(:other).order(:created_at)
  end
end
