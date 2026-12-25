require "test_helper"

class RedactorTest < ActiveSupport::TestCase
  test "hides emails, queries, secret paths and tokens" do
    assert_equal "to [email] failed", Redactor.clean("to joe.x+1@mail.example.com failed")
    assert_equal "GET /sign-in 500", Redactor.clean("GET /sign-in?token=abc123&x=1 500")
    assert_equal "/passwords/[hidden] /join/[hidden] /join/friend/[hidden] /passwords/new", Redactor.clean("/passwords/abc /join/ONE001 /join/friend/abc /passwords/new")
    assert_equal "key [hidden]", Redactor.clean("key a1b2c3d4e5f6a1b2c3d4e5f6a1b2")
  end

  test "a report stays useful" do
    {
      "Errno::ENOENT (No such file)" => "Errno::ENOENT (No such file)",
      "undefined local variable or method `foo' for an instance of Game Causes: more" => "undefined local variable or method foo for an instance of Game Causes: more",
      "undefined method 'hand' for nil" => "undefined method hand for nil",
      "Couldn't find Game with 'id'=1234" => "Couldn't find Game with id=1234",
      "DELETE /games/12 500 in 1234 ms" => "DELETE /games/12 500 in 1234 ms",
      "Job 2303069f-c119-4953-bfe2-ac1e89093fca took 12345.6ms" => "Job 2303069f-c119-4953-bfe2-ac1e89093fca took 12345.6ms"
    }.each { |given, wanted| assert_equal wanted, Redactor.clean_report(given) }
  end

  test "a report hides what is private" do
    {
      "to 203.0.113.9. Then fe80::1 and 2001:db8:0:0:1:2:3:4, ::ffff:203.0.113.9" => "to [address]. Then [address] and [address], ::ffff:[address]",
      "/files?token=0a1b2c3d-1111-2222-3333-444455556666&name=Alice" => "/files",
      "bad `my words' and 'don't tell Bob'" => "bad [hidden] and [hidden]",
      "call 604 555 1234 or ABC123" => "call [hidden] or [hidden]",
      "/join/2303069f-c119-4953-bfe2-ac1e89093fca" => "/join/[hidden]"
    }.each { |given, wanted| assert_equal wanted, Redactor.clean_report(given) }
  end

  test "keeps ordinary text" do
    text = "tap button.slot.-playable [pointerdown->hand#grab] in form /games/12/plays"
    assert_equal text, Redactor.clean(text)
  end
end
