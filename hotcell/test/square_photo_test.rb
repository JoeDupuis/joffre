require "test_helper"

class SquarePhotoTest < ActiveSupport::TestCase
  test "makes a small square jpeg without the details hidden in the file" do
    original = file_fixture("photo.jpg").binread
    assert_includes original, "SecretCamera"

    squared = Photo::Squarer.square(original)
    assert_equal [ 256, 256 ], jpeg_size(squared)
    assert_not_includes squared, "SecretCamera"
  end

  test "accepts a transparent picture" do
    assert_equal [ 256, 256 ], jpeg_size(Photo::Squarer.square(ChunkyPNG::Image.new(300, 500).to_blob))
  end

  test "refuses what is not a reasonable picture" do
    assert_nil Photo::Squarer.square("nope")
    assert_nil Photo::Squarer.square(%(<svg xmlns="http://www.w3.org/2000/svg" width="9" height="9"/>))
    assert_nil Photo::Squarer.square(file_fixture("photo.jpg").binread.first(300))
    assert_nil Photo::Squarer.square(picture(width: 2_001, height: 2_000))
  end

  test "handles several people at once" do
    original = picture(width: 1_000, height: 1_000)
    sizes = 8.times.map { Thread.new { jpeg_size(Photo::Squarer.square(original)) } }.map(&:value)
    assert_equal [ [ 256, 256 ] ], sizes.uniq
  end

  private

  def jpeg_size(bytes)
    assert bytes.start_with?("\xFF\xD8".b)
    bytes.match(/\xFF[\xC0\xC2]..\x08(..)(..)/mn).captures.map { |size| size.unpack1("n") }
  end
end
