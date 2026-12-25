require "test_helper"

class TesterTasksControllerTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  TASK = { task_key: "sk-ant-secret" }.freeze

  setup { sign_in_as(users(:one)) }

  test "only admins get in" do
    post tester_task_url, params: TASK
    assert_response :not_found
    delete tester_task_url
    assert_response :not_found
    assert_equal 0, TesterTask.count
  end

  test "an admin turns it on and off, and the key is never shown" do
    users(:one).update!(admin: true)
    assert_enqueued_with(job: AddAndroidTestersJob) { post tester_task_url, params: TASK }
    assert_redirected_to android_testers_url

    I18n.available_locales.each do |locale|
      users(:one).update!(locale:)
      get android_testers_url
      assert_select "#tester_task input[type=password]:not([value])"
      assert_not_includes response.body, "sk-ant-secret"
    end

    post tester_task_url, params: { task_key: "x" }
    assert flash[:alert].present?
    assert_equal "sk-ant-secret", TesterTask.sole.key

    delete tester_task_url
    assert_equal 0, TesterTask.count
  end

  test "the key stays out of the logs" do
    filter = ActiveSupport::ParameterFilter.new(Rails.application.config.filter_parameters)
    assert_equal "[FILTERED]", filter.filter(TASK.stringify_keys)["task_key"]
  end
end
