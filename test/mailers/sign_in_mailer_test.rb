require "test_helper"

class SignInMailerTest < ActionMailer::TestCase
  test "both versions say what Joffre is, in the reader's language" do
    mail = I18n.with_locale(:fr) { SignInMailer.code("someone@example.com", "123456").tap(&:message) }

    assert_match "Joffre est un jeu de cartes", mail.text_part.decoded
    assert_match "Joffre est un jeu de cartes", mail.html_part.decoded
    assert_match '<html lang="fr">', mail.html_part.decoded
    assert_match "123456", mail.text_part.decoded
  end

  test "replies go to an address that is read" do
    assert_equal [ "contact@joffre.ca" ], SignInMailer.code("someone@example.com", "123456").reply_to
  end
end
