require "test_helper"

class AcknowledgementsControllerTest < ActionDispatch::IntegrationTest
  setup do
    users(:one).update!(admin: true)
    sign_in_as(users(:one))
    @error = ErrorReport.create!(fingerprint: "a", error_class: "RuntimeError", last_occurred_at: 1.minute.ago)
    @other = ErrorReport.create!(fingerprint: "b", error_class: "KeyError", last_occurred_at: 1.minute.ago)
    @idea = ErrorReport.record_message(:idea, "Bigger cards", user: users(:two))
  end

  test "only admins can mark errors as seen" do
    users(:one).update!(admin: false)
    acknowledge(@error)

    assert_response :not_found
    assert_predicate @error.reload, :unseen?
  end

  test "an error is new until seen, and new again when it comes back" do
    get settings_url
    assert_select "a[href='#{error_reports_path}'] .count-badge", text: "2"

    acknowledge(@error)
    assert_redirected_to error_reports_url
    follow_redirect!
    assert_select ".seen-reports .report-card", 1
    assert_select ".seen-reports ##{dom_id(@error)}"
    assert_select ".games-list > .report-card form[action='#{acknowledgement_path}']", 1

    @error.reload.occurred!(message: "again", backtrace: nil, source: nil)
    get error_reports_url
    assert_select ".seen-reports", 0
  end

  test "an error that comes back after the page was opened stays new" do
    shown = @error.last_occurred_at
    @error.occurred!(message: "again", backtrace: nil, source: nil)
    acknowledge(@error, seen_until: shown)

    assert_predicate @error.reload, :unseen?
  end

  test "the button for all marks the errors on the page and leaves the comments" do
    get error_reports_url
    form = css_select(".report-heading form").first
    post form["action"], params: Rack::Utils.parse_nested_query(form.css("input[type=hidden]").map { |input| input.to_h.values_at("name", "value").map { |part| CGI.escape(part.to_s) }.join("=") }.join("&"))

    assert_equal [ @idea ], ErrorReport.unseen
    follow_redirect!
    assert_select ".seen-reports .report-card", 2
    assert_select ".report-heading", 0
  end

  test "marking a comment leads back to the comments" do
    acknowledge(@idea)
    assert_redirected_to player_comments_url
    assert_not_predicate @idea.reload, :unseen?
  end

  test "a missing or broken time is refused" do
    post acknowledgement_url, params: { ids: [ @error.id ], seen_until: "soon" }
    assert_response :bad_request
    assert_predicate @error.reload, :unseen?
  end

  private

  def acknowledge(report, seen_until: report.last_occurred_at)
    post acknowledgement_url, params: { ids: [ report.id ], seen_until: seen_until.iso8601(6) }
  end

  def dom_id(...) = ActionView::RecordIdentifier.dom_id(...)
end
