class PagesController < ApplicationController
  allow_unauthenticated_access

  def privacy
  end

  def terms
  end

  def changelog
    @days = Changelog.days
  end
end
