require "test_helper"

class AndroidAppTest < ActiveSupport::TestCase
  test "turns the key in the links file into the origin that Android sends" do
    assert_equal [ "android:apk-key-hash:QTgm8j8SMnljoy6Uv7owqoXyvEs0P_1U8EUhilULw0E" ], AndroidApp.passkey_origins
  end
end
