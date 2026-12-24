require "test_helper"

class RedactorTest < ActiveSupport::TestCase
  test "hides emails, queries, secret paths and tokens" do
    assert_equal "to [email] failed", Redactor.clean("to joe.x+1@mail.example.com failed")
    assert_equal "GET /sign-in 500", Redactor.clean("GET /sign-in?token=abc123&x=1 500")
    assert_equal "/passwords/[hidden] /join/[hidden] /passwords/new", Redactor.clean("/passwords/abc /join/ONE001 /passwords/new")
    assert_equal "key [hidden]", Redactor.clean("key a1b2c3d4e5f6a1b2c3d4e5f6a1b2")
  end

  test "keeps ordinary text" do
    text = "tap button.slot.-playable [pointerdown->hand#grab] in form /games/12/plays"
    assert_equal text, Redactor.clean(text)
  end
end
