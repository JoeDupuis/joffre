require "application_system_test_case"

class TracesTest < ApplicationSystemTestCase
  test "one tap can be followed from the phone to the server" do
    with_traces do
      visit new_session_path
      find("a[href*='session/password'], a[href*='sign_in_link'], a[href*='sign-in']", match: :first).click
      assert_no_current_path new_session_path
      sleep 0.3
      page.execute_script("traces.flush()")
      Timeout.timeout(5) { sleep 0.1 until traces("browser").any? { |row| row["name"] == "request" && row["tap"] } }

      asked = traces("browser").find { |row| row["name"] == "request" && row["tap"] }
      answered = traces("request").find { |row| row["id"] == asked["id"] }
      assert_equal asked["path"], answered["path"]
      assert_includes traces("browser").map { |row| row["name"] }, "page"
      assert_includes traces("browser").map { |row| row["name"] }, "visit"
      assert_empty traces.select { |row| row["path"] == "/traces" }
    end
  end
end
