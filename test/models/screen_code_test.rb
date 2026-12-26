require "test_helper"

class ScreenCodeTest < ActiveSupport::TestCase
  test "a code leads back to its game, hand and move" do
    [ [ 1, 1, 0 ], [ 30, 4, 14 ], [ 312, 3, 21 ], [ 98_765, 63, 36 ] ].each do |place|
      code = ScreenCode.write(*place)
      assert_match(/\A[BCHJLMPRTVXZ]{4,}\z/, code)
      assert_equal place.join("-"), ScreenCode.read(code)
      assert_equal place.join("-"), ScreenCode.read(code.downcase)
    end
  end

  test "every screen of a game has its own code" do
    codes = (30..31).to_a.product((0..63).to_a, (0..36).to_a).map { |place| ScreenCode.write(*place) }
    assert_equal codes.size, codes.uniq.size
  end

  test "letters that are never used are not read" do
    assert_nil ScreenCode.read("AOK")
  end
end
