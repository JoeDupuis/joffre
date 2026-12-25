class Features::MembersController < ApplicationController
  include AdminOnly

  def create
    found = identifiers.index_with { |identifier| find_person(identifier) }
    missing = found.select { |_, user| user.nil? }.keys
    added = feature.add(found.values.compact.uniq) if found.values.any?

    flash[:notice] = t(".success", count: added) if added
    flash[:alert] = t(".failure", missing: missing.to_sentence) if missing.any?
    redirect_back_or_to features_path
  end

  def destroy
    feature.memberships.find_by!(user_id: params[:id]).destroy!
    redirect_back_or_to features_path, notice: success_message
  end

  private

  def feature
    @feature ||= Feature.named(params[:feature_name])
  end

  def identifiers
    params[:people].to_s.split(/[\s,;]+/).compact_blank.uniq
  end

  def find_person(identifier)
    User.by_email_or_code(identifier).first || (User.humans.find_by(id: identifier) if identifier.match?(/\A\d+\z/))
  end
end
