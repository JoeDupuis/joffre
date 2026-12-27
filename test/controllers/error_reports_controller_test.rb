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
    assert_select ".report-card .message", text: "<b>boom</b>"
    assert_select ".report-card .title a", text: "##{@report.id} RuntimeError"
    get error_report_url(@report)
    assert_select "h1", text: "##{@report.id} RuntimeError"

    delete error_report_url(@report)
    assert_redirected_to error_reports_url
    assert_not ErrorReport.exists?(@report.id)
  end

  test "admins see who hit an error and what they did" do
    users(:one).update!(admin: true)
    @report.events.create!(user: users(:two), game: games(:one), page: "/games/1", steps: [ [ 3, "tap <b>" ] ])

    get error_report_url(@report)
    assert_select ".error-detail", text: /Player: #{users(:two).name}/
    assert_select ".steps li", text: /tap <b>/
  end

  test "a key reads the errors and nothing else" do
    users(:two).update!(admin: true)
    @report.events.create!(user: users(:one), steps: [])
    headers = { "Authorization" => "Bearer #{users(:two).new_error_key!}" }
    sign_out

    get error_reports_url(format: :json), headers: headers
    assert_equal [ @report.id, [ users(:one).name ] ], response.parsed_body.first.then { |report| [ report["id"], report["players"].pluck("name") ] }
    get error_report_url(@report, format: :json), headers: headers
    assert_equal users(:one).name, response.parsed_body.dig("events", 0, "player", "name")
    assert_not_includes response.body, users(:one).email_address

    [ error_reports_url, settings_url, games_url ].each do |page|
      get page, headers: headers
      assert_redirected_to new_session_path(back: URI(page).path)
    end
    delete error_report_url(@report, format: :json), headers: headers
    assert ErrorReport.exists?(@report.id)

    users(:two).update!(admin: false)
    get error_reports_url(format: :json), headers: headers
    assert_redirected_to new_session_path
  end

  test "a wrong or missing key reads nothing" do
    sign_out
    [ {}, { "Authorization" => "Bearer " }, { "Authorization" => "Bearer nope" } ].each do |headers|
      get error_reports_url(format: :json), headers: headers
      assert_redirected_to new_session_path
    end
  end

  test "admins make a key, see it once and turn it off" do
    post error_key_url
    assert_response :not_found

    users(:one).update!(admin: true)
    post error_key_url
    follow_redirect!
    key = css_select(".error-key .key").text
    assert_equal users(:one), User.with_error_key(key)

    get error_reports_url
    assert_select ".error-key .key", 0
    delete error_key_url
    assert_nil User.with_error_key(key)
  end
end
