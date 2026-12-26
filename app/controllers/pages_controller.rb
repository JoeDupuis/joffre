class PagesController < ApplicationController
  allow_unauthenticated_access

  def guide
  end

  def privacy
  end

  def terms
  end

  def changelog
    @days = Changelog.days
  end
end
