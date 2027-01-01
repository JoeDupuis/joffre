require "test_helper"

class ShrinkScreenshotTest < ActiveSupport::TestCase
  test "keeps the shape and the size of a small picture, without the details hidden in the file" do
    original = file_fixture("photo.jpg").binread
    shrunk = Screenshot::Shrinker.shrink(original)
    assert_equal jpeg_size(original), jpeg_size(shrunk)
    assert_not_includes shrunk, "SecretCamera"
  end

  test "shrinks a large screenshot" do
    assert_equal [ 2_000, 923 ], jpeg_size(Screenshot::Shrinker.shrink(picture(width: 1_290, height: 2_796)))
  end

  test "refuses what is not a picture" do
    assert_nil Screenshot::Shrinker.shrink("nope")
    assert_nil Screenshot::Shrinker.shrink(%(<svg xmlns="http://www.w3.org/2000/svg" width="9" height="9"/>))
  end
end
