class ApplicationMailer < ActionMailer::Base
  ADDRESS = "no-reply@joffre.ca"

  default from: "Joffre <#{ADDRESS}>"
  layout "mailer"
end
