require "test_helper"

class PasswordsMailerTest < ActionMailer::TestCase
  test "reset follows the account's saved language" do
    user = users(:one)
    user.update!(locale: "fr")

    mail = I18n.with_locale(:en) { PasswordsMailer.reset(user) }

    assert_equal "Changer votre mot de passe Joffre", mail.subject
    assert_match "15 minutes", mail.text_part.body.to_s
    assert_match "Vous avez 15 minutes", mail.html_part.body.to_s
  end

  test "reset falls back to the current language" do
    user = users(:one)

    mail = I18n.with_locale(:en) { PasswordsMailer.reset(user) }

    assert_equal "Reset your password", mail.subject
    assert_equal [ "no-reply@joffre.ca" ], mail.from
  end
end
