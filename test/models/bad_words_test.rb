require "test_helper"

class BadWordsTest < ActiveSupport::TestCase
  test "hides bad words in both languages and keeps the rest" do
    {
      "oh shit, sorry" => "oh s***, sorry",
      "FUCK!" => "F***!",
      "fuuuuck" => "f******",
      "Tabarnak, belle levée" => "T*******, belle levée",
      "maudite câlisse" => "maudite c******",
      "d'la marde" => "d'la m****",
      "t’es un enculé" => "t’es un e*****",
      "sh!t and $hit" => "s*** and $***",
      "f u c k" => "f * * *",
      "ferme ta gueule" => "f**** t* g*****",
      "motherfucking" => "m************"
    }.each { |text, hidden| assert_equal hidden, BadWords.hide(text) }
  end

  test "leaves ordinary words alone" do
    [
      "I pass, class!", "Scunthorpe", "J'ai du retard", "Le chat de la chatte", "une bite de fromage", "455 points",
      "assez", "as de coeur", "Dick a gagné", "compute", "shitake", "a b c d", "Je passe", "l'hôte", "cul-de-sac", "Bonne main 5-7!",
      "un con", "Fifi", "calvaire", "maudit", "la passe", "cocktail", "analyse", "saucisse", "pédale"
    ].each { |text| assert_equal text, BadWords.hide(text) }
  end

  test "a name can't hold a bad word but real names pass" do
    [ "Fuck You", "xXfuckerXx", "Sale Pute", "Big A$$", "Hitler" ].each { |name| assert BadWords.in_name?(name), name }
    [ "Dick Tremblay", "Criss", "Kike", "Cassandra", "Marcel Couillard", "Phuc", "Joe", "李雷", "Assia", "J. P. Roy", "Nazih" ].each { |name| assert_not BadWords.in_name?(name), name }
  end
end
