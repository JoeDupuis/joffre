class WordFiltersController < ApplicationController
  def update
    Current.user.update_columns(hide_bad_words: params[:hide] == "true")
    redirect_back_or_to settings_path
  end
end
