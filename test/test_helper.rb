ENV["RAILS_ENV"] ||= "test"
require_relative "../config/environment"
require "rails/test_help"
require_relative "test_helpers/session_test_helper"
require_relative "test_helpers/broadcast_test_helper"
require_relative "test_helpers/web_push_test_helper"
require_relative "test_helpers/turnstile_test_helper"
require_relative "test_helpers/passkey_test_helper"
require_relative "test_helpers/photo_test_helper"
require_relative "test_helpers/trace_test_helper"

module ActiveSupport
  class TestCase
    include SessionTestHelper
    include BroadcastTestHelper
    include WebPushTestHelper
    include TurnstileTestHelper
    include PasskeyTestHelper
    include PhotoTestHelper
    include TraceTestHelper
    # Run tests in parallel with specified workers
    parallelize(workers: :number_of_processors)

    # Setup all fixtures in test/fixtures/*.yml for all tests in alphabetical order.
    fixtures :all

    # Add more helper methods to be used by all tests here...
  end
end
