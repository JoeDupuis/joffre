class ApplicationMailer < ActionMailer::Base
  ADDRESS = "no-reply@joffre.ca"

  default from: "Joffre <#{ADDRESS}>", reply_to: "Joffre <contact@joffre.ca>"
  layout "mailer"
end
