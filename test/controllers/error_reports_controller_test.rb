require "test_helper"

class ErrorReportsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @report = ErrorReport.create!(fingerprint: "a", error_class: "RuntimeError", message: "<b>boom</b>", backtrace: "app/x.rb:1", occurrences: 2, last_occurred_at: Time.current)
    sign_in_as(users(:one))
  end

  test "other players cannot see error reports" do
    get error_reports_url
    assert_response :not_found

    delete error_report_url(@report)
    assert_response :not_found
    assert ErrorReport.exists?(@report.id)
  end

  test "admins see and clear error reports" do
    users(:one).update!(admin: true)

    get settings_url
    assert_select "a[href='#{error_reports_path}']"
    get error_reports_url
    assert_select ".game-item .info", text: "<b>boom</b>"

    delete error_report_url(@report)
    assert_redirected_to error_reports_url
    assert_not ErrorReport.exists?(@report.id)
  end
end
