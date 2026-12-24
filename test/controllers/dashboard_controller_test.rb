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
end
