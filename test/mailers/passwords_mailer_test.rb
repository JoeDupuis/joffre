require "test_helper"

class PasswordsMailerTest < ActionMailer::TestCase
  test "reset follows the account's saved language" do
    user = users(:one)
    user.update!(locale: "fr")

    mail = I18n.with_locale(:en) { PasswordsMailer.reset(user) }

    assert_equal "Réinitialiser votre mot de passe", mail.subject
    assert_match "15 prochaines minutes", mail.text_part.body.to_s
    assert_match "cette page de réinitialisation", mail.html_part.body.to_s
  end

  test "reset falls back to the current language" do
    user = users(:one)

    mail = I18n.with_locale(:en) { PasswordsMailer.reset(user) }

    assert_equal "Reset your password", mail.subject
    assert_equal [ "no-reply@joffre.dupuis.io" ], mail.from
  end
end
