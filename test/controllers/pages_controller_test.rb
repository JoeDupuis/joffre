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
        [ "<h2>", "<li>", "<p>", "link_to", "contact_link" ].map { |part| text.scan(part).size }
      end
      assert_equal(*counts, page)
    end
  end

  test "no page waits for a stylesheet from another site" do
    get new_session_path
    assert_select "link[rel=stylesheet]", minimum: 1
    assert_select "link[rel=stylesheet][href^=http]", 0
    assert_select "link[rel=preload][as=font]", 2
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

  test "contact is the feedback form when there is no public address" do
    address = Rails.configuration.x.contact_email
    Rails.configuration.x.contact_email = nil
    get privacy_path
    assert_select ".policy a[href='#{new_problem_path}']"

    Rails.configuration.x.contact_email = "contact@example.com"
    [ privacy_path, terms_path ].each do |path|
      get path
      assert_select ".policy a[href='mailto:contact@example.com']"
      assert_select ".policy a[href='#{new_problem_path}']", 0
    end
  ensure
    Rails.configuration.x.contact_email = address
  end
end
