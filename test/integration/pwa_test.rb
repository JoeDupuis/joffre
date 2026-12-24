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
    manifest["icons"].each { |icon| assert_path_exists Rails.public_path.join(icon["src"].delete_prefix("/")) }
  end

  test "the browser tab wears the Christmas hat only while its switch is on" do
    get new_session_url
    assert_equal %w[/hat.png /hat.svg], tab_icons

    features(:christmas_hats).update!(everyone: true, ends_on: Date.new(2027, 1, 6))
    travel_to Time.utc(2027, 1, 6, 20) do
      get new_session_url
      assert_equal %w[/hat-christmas.png /hat-christmas.svg], tab_icons
      assert_select "link[rel='apple-touch-icon'][href='/hat.png']"
    end

    travel_to Time.utc(2027, 1, 7, 20) do
      get new_session_url
      assert_equal %w[/hat.png /hat.svg], tab_icons
    end
  end

  test "service worker shows pushed notifications" do
    get pwa_service_worker_url(format: :js)

    assert_response :success
    assert_includes response.body, "showNotification"
    assert_includes response.body, "notificationclick"
  end

  private
    def tab_icons
      css_select("link[rel='icon']").map { |link| link["href"] }.each do |href|
        assert_path_exists Rails.public_path.join(href.delete_prefix("/"))
      end
    end
end
