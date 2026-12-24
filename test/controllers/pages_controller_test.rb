require "test_helper"

class PagesControllerTest < ActionDispatch::IntegrationTest
  test "privacy and terms are open to everyone in both languages" do
    { "en" => [ "Privacy policy", "Terms of use" ], "fr" => [ "Politique de confidentialité", "Conditions d’utilisation" ] }.each do |locale, titles|
      [ privacy_path, terms_path ].zip(titles) do |path, title|
        get path, headers: { "Accept-Language" => locale }

        assert_response :success
        assert_select "h1", title
        assert_select ".policy h2", minimum: 5
      end
    end
  end

  test "both languages have the same sections" do
    %w[ privacy terms ].each do |page|
      counts = %w[ en fr ].map do |locale|
        text = Rails.root.join("app/views/pages/_#{page}.#{locale}.html.erb").read
        [ "<h2>", "<li>", "<p>", "link_to" ].map { |part| text.scan(part).size }
      end
      assert_equal(*counts, page)
    end
  end

  test "sign in and settings link to both" do
    get new_session_path
    assert_select "a[href='#{privacy_path}']"
    assert_select "a[href='#{terms_path}']"

    sign_in_as(users(:one))
    get settings_path
    assert_select "a[href='#{privacy_path}']"
    assert_select "a[href='#{terms_path}']"
  end
end
