require "application_system_test_case"

class TracesTest < ApplicationSystemTestCase
  test "one tap can be followed from the phone to the server" do
    with_traces do
      User.create!(name: "Alice", email_address: "alice@joffre.test", password: "password")
      visit password_session_path
      fill_in "email_address", with: "alice@joffre.test"
      fill_in "password", with: "password"
      find("form[action='/session'] [type=submit]").click
      assert_no_current_path password_session_path
      visit root_path
      click_on "New Game"
      assert_current_path new_game_path
      fill_in "Name", with: "Private words"
      click_on "Create Game"
      assert_text "Private words"
      sleep 0.3
      page.execute_script("traces.flush()")
      Timeout.timeout(5) { sleep 0.1 until traces("browser").any? { |row| row["redirect_ms"] && row["path"] == "/games" } }

      asked = traces("browser").find { |row| row["redirect_ms"] && row["path"] == "/games" }
      shown = traces("request").find { |row| row["id"] == asked["id"] }
      sent = traces("request").find { |row| row["turbo"] == shown["turbo"] && row["status"] == 302 }
      assert_equal [ "GamesController#create", "GamesController#show" ], [ sent["name"], shown["name"] ]
      assert_equal "/games", asked["path"]
      assert_equal 1, traces("browser").count { |row| row["name"] == "page" && row["path"] == "/" }
      assert_not_includes traces.to_json, "Private words"
      assert_includes traces("browser").map { |row| row["name"] }, "page"
      assert_includes traces("browser").map { |row| row["name"] }, "visit"
      assert_empty traces.select { |row| row["path"] == "/traces" }
    end
  end
end
