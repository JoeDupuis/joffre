require "test_helper"

class VisitPlaceTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:one)
    sign_in_as(@user)
    @user.update_columns(last_active_at: nil)
  end

  test "saves the city and region of a visit, once an hour" do
    visit_from("Montréal", "Quebec")
    assert_equal [ "Montréal", "Quebec" ], place

    visit_from("Toronto", "Ontario")
    assert_equal [ "Montréal", "Quebec" ], place

    travel 2.hours
    visit_from("Toronto", "Ontario")
    assert_equal [ "Toronto", "Ontario" ], place
  end

  test "keeps the last known place when Cloudflare has no guess" do
    @user.update_columns(city: "Gatineau", region: "Quebec")
    get root_url

    assert_equal [ "Gatineau", "Quebec" ], place
    assert_not_nil @user.reload.last_active_at
  end

  test "forgets the old region when the new city has none" do
    @user.update_columns(city: "Gatineau", region: "Quebec")
    get root_url, headers: { "CF-IPCity" => "Monaco" }

    assert_equal [ "Monaco", nil ], place
  end

  test "survives broken and very long names" do
    visit_from("Qu\xE9bec #{"a" * 200}", " ")

    assert_equal [ "Qubec #{"a" * 94}", nil ], place
  end

  private

  def visit_from(city, region)
    get root_url, headers: { "CF-IPCity" => city.b, "CF-Region" => region.b }
    assert_response :success
  end

  def place
    @user.reload.then { |user| [ user.city, user.region ] }
  end
end
