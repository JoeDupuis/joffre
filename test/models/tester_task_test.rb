require "test_helper"

class TesterTaskTest < ActiveSupport::TestCase
  test "keeps one key, sealed" do
    2.times { |number| assert TesterTask.replace(" sk-ant-#{number} ").persisted? }

    task = TesterTask.sole
    assert_equal "sk-ant-1", task.key
    assert_not_includes task.sealed_key, "sk-ant"
  end

  test "something that isn't a key leaves the one already there" do
    TesterTask.replace("sk-ant-key")
    [ "", "nope", "sk-ant-a\nb" ].each { |key| assert_not TesterTask.replace(key).persisted? }
    assert_equal "sk-ant-key", TesterTask.sole.key
  end

  test "sends only the address and the link" do
    tester = AndroidTester.create!(user: users(:two), email_address: "two@gmail.com")
    task = TesterTask.replace("sk-ant-key")
    asked = []
    http = Object.new
    http.define_singleton_method(:post) { |*all| asked << all; Net::HTTPOK.new("1.1", "200", "OK") }
    replacing(Net::HTTP, :start, ->(*, **, &block) { block.call(http) }) { task.start([ tester ]) }

    path, body, headers = asked.sole
    assert_equal URI(TesterTask::URL).path, path
    assert_equal "Bearer sk-ant-key", headers["Authorization"]
    entry = JSON.parse(JSON.parse(body)["text"]).sole
    assert_equal %w[ address link ], entry.keys
    assert_equal "two@gmail.com", entry["address"]
    assert_match %r{\Ahttps?://[^/]+/android_testers/[^/]+/added\z}, entry["link"]
  end

  test "says so when Claude refuses or does not answer" do
    task = TesterTask.replace("sk-ant-key")
    replacing(Net::HTTP, :start, ->(*, **) { Net::HTTPUnauthorized.new("1.1", "401", "No") }) do
      assert_raises(TesterTask::Unavailable) { task.start([]) }
    end
    replacing(Net::HTTP, :start, ->(*, **) { raise Net::OpenTimeout }) do
      assert_raises(TesterTask::Unavailable) { task.start([]) }
    end
  end
end
