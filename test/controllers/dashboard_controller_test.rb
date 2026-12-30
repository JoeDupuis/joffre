require "test_helper"

class DashboardControllerTest < ActionDispatch::IntegrationTest
  test "dashboard requires authentication" do
    get root_url
    assert_redirected_to new_session_path

    sign_in_as(users(:one))
    get root_url
    assert_response :success
  end

  test "keeps Cloudflare from hiding email addresses" do
    sign_in_as(users(:one))
    get settings_url

    protected_html = response.body[/<!--email_off-->(.*)<!--\/email_off-->/m, 1]
    assert_includes protected_html.to_s, users(:one).email_address
  end

  test "makes a new player's friend link before reading the page's data" do
    user = users(:one)
    user.update!(friend_link_token: nil)
    sign_in_as(user)
    queries = []
    ActiveSupport::Notifications.subscribed(->(*, payload) { queries << payload[:sql] }, "sql.active_record") { get root_url }

    assert_response :success
    assert_select "#friend-link input[value$=?]", user.reload.friend_link_token
    made = queries.index { |sql| sql.start_with?("UPDATE") && sql.include?("friend_link_token") }
    assert_operator made, :<, queries.index { |sql| sql.include?('FROM "games"') }
  end
end
