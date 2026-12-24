module PagesHelper
  def contact_link(text)
    address = Rails.configuration.x.contact_email
    return link_to(text, new_problem_path) unless address

    safe_join([ mail_to(address, text), " (#{address})" ])
  end
end
