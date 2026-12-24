class SignInMailerPreview < ActionMailer::Preview
  def link
    SignInMailer.link("someone@example.com", "preview")
  end

  def code
    SignInMailer.code("someone@example.com", "123456")
  end
end
