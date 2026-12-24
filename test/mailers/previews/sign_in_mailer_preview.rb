class SignInMailerPreview < ActionMailer::Preview
  def link
    SignInMailer.link("someone@example.com", "preview")
  end
end
