require "test_helper"

class PwaTest < ActionDispatch::IntegrationTest
  test "pages link the web app manifest" do
    get new_session_url

    assert_select "link[rel='manifest'][href=?]", pwa_manifest_path(format: :json)
  end

  test "manifest makes Joffre installable as a standalone app" do
    get pwa_manifest_url(format: :json)

    assert_response :success
    manifest = JSON.parse(response.body)
    assert_equal "standalone", manifest["display"]
    assert_equal "/", manifest["scope"]
  end

  test "service worker shows pushed notifications" do
    get pwa_service_worker_url(format: :js)

    assert_response :success
    assert_includes response.body, "showNotification"
    assert_includes response.body, "notificationclick"
  end
end
