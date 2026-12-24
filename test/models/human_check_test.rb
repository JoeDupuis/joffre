require "test_helper"

class HumanCheckTest < ActiveSupport::TestCase
  test "it lets everyone through when no keys are set" do
    assert_not HumanCheck.enabled?
    assert HumanCheck.passed?(nil)
  end

  test "it follows the answer" do
    with_turnstile(success: true) { assert HumanCheck.passed?("token") }
    with_turnstile({ success: false, "error-codes": [ "invalid-input-response" ] }) { assert_not HumanCheck.passed?("token") }
    with_turnstile({ success: false, "error-codes": [ "bad-request" ] }) { assert_not HumanCheck.passed?("token") }
  end

  test "it refuses a missing or malformed token without asking" do
    with_turnstile do |tokens|
      [ nil, "", { "a" => "b" }, "x" * 2049 ].each { |token| assert_not HumanCheck.passed?(token) }
      assert_empty tokens
    end
  end

  test "it lets people through and reports the problem when the check is out of order" do
    outages = [
      Net::OpenTimeout.new,
      SocketError.new,
      { success: false, "error-codes": [ "invalid-input-secret" ] },
      { success: false, "error-codes": [ "internal-error" ] },
      TurnstileTestHelper::Answer.new("502", "<html>")
    ]

    outages.each do |outage|
      with_turnstile(outage) do
        assert_error_reported(HumanCheck::Unavailable) { assert HumanCheck.passed?("token") }
      end
    end
  end
end
