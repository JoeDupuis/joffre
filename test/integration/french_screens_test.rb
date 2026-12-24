require "test_helper"

class FrenchScreensTest < ActionDispatch::IntegrationTest
  test "sign in and sign up pages follow a french browser" do
    get new_session_path, headers: { "Accept-Language" => "fr-CA,fr;q=0.9" }
    assert_select "h1", "Connexion"
    assert_select "input[type=submit][value='M’envoyer un lien de connexion']"

    get password_session_path, headers: { "Accept-Language" => "fr-CA" }
    assert_select "h1", "Connexion avec un mot de passe"

    get new_password_path, headers: { "Accept-Language" => "fr-CA" }
    assert_select "h1", "Mot de passe oublié?"
  end

  test "signed out pages offer both languages" do
    [ new_session_path, password_session_path, new_password_path ].each do |path|
      get path
      assert_select "form[action='#{locale_path}'] button.segment", 2
    end
  end

  test "a failed sign in explains itself in french" do
    post session_path, params: { email_address: "nobody@example.com", password: "nope" }, headers: { "Accept-Language" => "fr" }
    follow_redirect!(headers: { "Accept-Language" => "fr" })

    assert_select ".flash-alert", "Essayez une autre adresse courriel ou un autre mot de passe."
  end

  test "signed in screens are in french" do
    user = users(:one)
    user.update!(locale: "fr")
    sign_in_as(user)

    get root_path
    assert_select "h1", "Bienvenue au Joffre"
    assert_select ".hero .settings-link", "Réglages"

    get settings_path
    assert_select "h1", "Réglages"
    assert_select ".settings-panel .segment.-on", "FR"
    assert_select "a[href='#{new_problem_path}']", "Un commentaire?"

    get new_problem_path
    assert_select "h1", "Un commentaire?"

    get games_path
    assert_select "h1", "Mes parties"
    assert_select ".game-status", text: /En attente de joueurs|Prête à commencer|équipe 1/

    get new_game_path
    assert_select "h1", "Nouvelle partie"
    assert_select "label", "Score à atteindre"

    get new_games_player_path
    assert_select "h1", "Rejoindre une partie"

    get friendships_path
    assert_select "h1", "Amis"

    get new_friendship_path
    assert_select "h1", "Envoyer une demande d’ami"

    get new_game_invitation_path(games(:one))
    assert_select "h1", "Inviter à Game One"

    get game_path(games(:one))
    assert_select ".share-game .code-row span", "Code de la partie"
    assert_select ".team-display .title", "Équipes (#{games(:one).players.count}/4 joueurs)"
  end

  test "form errors use french attribute names" do
    user = users(:one)
    user.update!(locale: "fr")
    sign_in_as(user)

    post games_players_path, params: { player: { game_code: "ZZZZZZ" } }

    assert_response :unprocessable_entity
    assert_select ".error-display li", "Partie introuvable : vérifiez le code"
  end
end
