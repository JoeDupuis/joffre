module PersonScoped
  extend ActiveSupport::Concern

  included do
    before_action :set_person
    helper_method :back_to_person, :back_from_person
  end

  private

  def set_person
    @person = Current.user.people_met.find(params[:person_id] || params[:id])
    @game = Current.user.games.find_by(id: params[:game_id])
  end

  def back_to_person
    Current.user.people_met.exists?(@person.id) ? person_path(@person, game_id: @game&.id) : settings_path
  end

  def back_from_person
    @game ? game_path(@game) : friendships_path
  end
end
