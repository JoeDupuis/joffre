class SignInMailerPreview < ActionMailer::Preview
  def link
    SignInMailer.link("someone@example.com", "preview", "123456")
  end
end
