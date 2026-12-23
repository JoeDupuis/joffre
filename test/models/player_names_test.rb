require "test_helper"

class PlayerNamesTest < ActiveSupport::TestCase
  test "keeps names that fit" do
    assert_equal [ "Anne-Frédérique", "Luc Roy", "J" ], labels("Anne-Frédérique", "Luc Roy", "J")
  end

  test "shortens long names to the first name" do
    assert_equal [ "Christopher", "WWWWWWWWWWWWWWW…" ], labels("Christopher Montgomery-Smith", "W" * 40)
  end

  test "tells apart players who share a first name" do
    assert_equal [ "J-P Tremblay", "J-P Gagnon", "Christopher M.", "Christopher S." ],
      labels("Jean-Philippe Tremblay", "Jean-Philippe Gagnon", "Christopher Montgomery", "Christopher Smithson")
  end

  test "numbers players with the same name" do
    assert_equal [ "Marc", "marc 2", "Marc 3" ], labels("Marc", "marc", "Marc")
    assert_equal [ "WWWWWWWWWWWWWWW…", "WWWWWWWWWWWWW… 2" ], labels("W" * 20, "W" * 20)
    assert_equal [ "Marc", "Marc 3", "Marc 2" ], labels("Marc", "Marc", "Marc 2")
  end

  test "isolates right to left names" do
    assert_equal [ "\u2068محمد\u2069" ], labels("محمد")
  end

  test "gives each player different initials" do
    assert_equal [ "L", "M" ], initials("Luc", "marie")
    assert_equal [ "JT", "JG", "JR" ], initials("Jean-Philippe Tremblay", "Jean-Philippe Gagnon", "Jean-Philippe Roy")
    assert_equal [ "Ma", "M2" ], initials("Marc", "Marc")
    assert_equal [ "1", "2" ], initials("Marie-Claude", "Marie-Catherine")
  end

  test "keeps an emoji whole in the initial" do
    assert_equal [ "👨‍👩‍👧‍👦" ], initials("👨‍👩‍👧‍👦 Roy")
  end

  test "cleans invisible characters and stacked accents" do
    assert_equal "Marc Roy", PlayerNames.clean("  Marc\u200B \n\u202E Roy ")
    assert_equal "", PlayerNames.clean("\u200B\u3164\u200D")
    assert_operator PlayerNames.clean("Z#{"\u0338" * 30}").length, :<=, 3
    assert_equal "Élodie", PlayerNames.clean("E\u0301lodie")
  end

  test "keeps the vowel and tone marks of other scripts" do
    [ "ကျော်", "ज़ाँ", "น้ำผึ้ง", "Nguyễn" ].each do |name|
      assert_equal name.unicode_normalize(:nfc), PlayerNames.clean(name)
    end
  end

  private

  def users(*names)
    names.map { |name| User.new.tap { |user| user[:name] = name } }
  end

  def labels(*names)
    list = users(*names)
    list.map { |user| PlayerNames.new(list).label(user) }
  end

  def initials(*names)
    list = users(*names)
    list.map { |user| PlayerNames.new(list).initials(user) }
  end
end
