require "test_helper"

class TesterTaskTest < ActiveSupport::TestCase
  setup { Rails.configuration.x.android_tester_task_key = "sk-ant-key" }
  teardown { Rails.configuration.x.android_tester_task_key = nil }

  test "sends only the address and the link" do
    tester = AndroidTester.create!(user: users(:two), email_address: "two@gmail.com")
    asked = []
    http = Object.new
    http.define_singleton_method(:post) { |*all| asked << all; Net::HTTPOK.new("1.1", "200", "OK") }
    replacing(Net::HTTP, :start, ->(*, **, &block) { block.call(http) }) { TesterTask.start([ tester ]) }

    path, body, headers = asked.sole
    assert_equal TesterTask::URL.path, path
    assert_equal "Bearer sk-ant-key", headers["Authorization"]
    entry = JSON.parse(JSON.parse(body)["text"]).sole
    assert_equal %w[ address link ], entry.keys
    assert_equal "two@gmail.com", entry["address"]
    assert_match %r{\Ahttps?://[^/]+/android_testers/[^/]+/added\z}, entry["link"]
  end

  test "says so when Claude refuses or does not answer" do
    replacing(Net::HTTP, :start, ->(*, **) { Net::HTTPUnauthorized.new("1.1", "401", "No") }) do
      assert_raises(TesterTask::Unavailable) { TesterTask.start([]) }
    end
    replacing(Net::HTTP, :start, ->(*, **) { raise Net::OpenTimeout }) do
      assert_raises(TesterTask::Unavailable) { TesterTask.start([]) }
    end
  end
end
