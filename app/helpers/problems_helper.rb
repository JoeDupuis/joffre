module ProblemsHelper
  def feedback_corner?
    Current.user.present? && controller_name != "problems" && params[:token].blank?
  end

  def feedback_path_from_here
    new_problem_path({ game_id: @game&.id, from: (request.path if request.get?) }.compact)
  end
end
