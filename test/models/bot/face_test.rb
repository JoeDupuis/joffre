require "test_helper"

class Bot::FaceTest < ActiveSupport::TestCase
  test "every bot has its own picture" do
    pictures = Bot::NAMES.map { |name| Bot::Face.picture(Bot.named(name)) }

    assert_equal Bot::NAMES.size, pictures.uniq.size
    pictures.each { |picture| assert_path_exists Rails.root.join("app/assets/images", picture) }
  end

  test "only a bot with a picture goes by its first name" do
    assert_equal "Fernande", Bot::Face.name(Bot.named("Fernande Bot"))
    assert_equal "Old Bot", Bot::Face.name(User.new(name: "Old Bot", bot: true))

    person = User.new(name: "Fernande Bot")
    assert_nil Bot::Face.picture(person)
    assert_equal "Fernande Bot", Bot::Face.name(person)
  end

  test "a bot keeps its full name beside a person with the same first name" do
    person = User.new(name: "lucette")

    assert_equal [ "lucette", "Lucette Bot" ], labels([ person, Bot.named("Lucette Bot") ], faces: true)
    assert_equal [ "Réjean", "Lucette" ], labels([ Bot.named("Réjean Bot"), Bot.named("Lucette Bot") ], faces: true)
  end

  test "lists without pictures keep the full name" do
    assert_equal [ "Lucette Bot" ], labels([ Bot.named("Lucette Bot") ])
  end

  private

  def labels(users, **options)
    names = PlayerNames.new(users, **options)
    users.map { |user| names.label(user) }
  end
end
