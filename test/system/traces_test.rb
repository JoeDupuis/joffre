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

  test "an open table times the way to Cloudflare and to the server, and other pages don't" do
    with_traces do
      user = User.create!(name: "Alice", email_address: "alice@joffre.test", password: "password")
      visit password_session_path
      fill_in "email_address", with: user.email_address
      fill_in "password", with: "password"
      find("form[action='/session'] [type=submit]").click
      assert_no_current_path password_session_path
      visit root_path
      sleep 5.5
      visit new_game_path
      click_on "Create Game"
      assert_current_path(/games\/\d+/)
      Timeout.timeout(15) do
        sleep 0.5 and page.execute_script("traces.flush()") until traces("browser").any? { |row| row["name"] == "path check" }
      end

      checks = traces("browser").select { |row| row["name"] == "path check" }
      assert_equal [ current_path ], checks.pluck("path").uniq
      assert_operator checks.first["server_ms"], :>, 0
      assert_equal "City Status404", checks.first["error"]
      assert_equal user.id, checks.first["user"]

      page.execute_script("Response.prototype.text = () => { window.stuck = true; return new Promise(() => {}) }")
      Timeout.timeout(10) { sleep 0.1 until page.evaluate_script("window.stuck === true") }
      sleep 1
      page.execute_script("Object.defineProperty(document, 'hidden', { value: true, configurable: true }); document.dispatchEvent(new Event('visibilitychange'))")
      Timeout.timeout(15) { sleep 0.2 until traces("browser").any? { |row| row["error"] == "City Unfinished Server Unfinished" } }
      cut = traces("browser").find { |row| row["error"] == "City Unfinished Server Unfinished" }
      assert_operator cut["server_ms"], :>=, 900
    end
  end

  test "someone who only looks at the sign-in page sends nothing" do
    with_traces do
      visit new_session_path
      find("body").click
      page.execute_script("traces.flush()")
      visit password_session_path
      page.execute_script("traces.flush()")
      sleep 0.5
      assert_empty traces("browser")

      page.execute_script("problems.report('Something broke')")
      page.execute_script("traces.flush()")
      wait_for_rows("error")
      assert_equal [ "/session/new", "/session/password" ], traces("browser").select { |row| row["name"] == "page" }.map { |row| row["path"] }.sort
    end
  end

  test "a sign-in that ends quietly can be followed, before and after signing in" do
    with_traces do
      user = User.create!(name: "Alice", email_address: "alice@joffre.test", password: "password")
      visit password_session_path
      execute_script <<~JS
        PublicKeyCredential.isConditionalMediationAvailable = async () => false
        navigator.credentials.get = () => new Promise((_, reject) => setTimeout(() => reject(new DOMException("Not allowed by the user", "NotAllowedError")), 800))
        console.warn("careful", { name: "Private words" }, document.body)
        window.dispatchEvent(new ErrorEvent("error", { error: new TypeError("nothing here"), message: "nothing here" }))
        document.dispatchEvent(new Event("visibilitychange"))
      JS
      click_on "Use a passkey from another device"
      assert_text "Use your email this time"
      page.execute_script("traces.flush()")
      wait_for_rows("message")

      rows = traces("browser")
      ended = rows.find { |row| row["name"] == "passkey not used" }
      assert_equal [ "NotAllowedError", "Not allowed by the user", "/session/password" ], ended.values_at("error", "detail", "path")
      assert_operator ended["ms"], :>=, 700
      assert_equal "passkey_sessions.button.failed", rows.find { |row| row["name"] == "message" }["message"]
      assert_match(/\Acareful Object body/, rows.find { |row| row["name"] == "console" && row["level"] == "warn" }["detail"])
      assert(rows.any? { |row| row.values_at("name", "error", "detail") == [ "error", "TypeError", "nothing here" ] })
      assert(rows.any? { |row| row["name"] == "tap" && row["tap"].include?("passkey#signInFromElsewhere") })
      assert_empty rows.filter_map { |row| row["user"] }

      visit password_session_path
      fill_in "email_address", with: user.email_address
      fill_in "password", with: "password"
      find("form[action='/session'] [type=submit]").click
      assert_no_current_path password_session_path
      visit settings_path
      find("body").click
      page.execute_script("traces.flush()")
      Timeout.timeout(5) { sleep 0.1 until traces("browser").any? { |row| row["user"] == user.id } }

      assert_equal 1, traces("browser").map { |row| row["visit"] }.uniq.size
      assert_match Tracing::ID, traces("browser").first["visit"]
      assert_not_includes traces.to_json, "Private words"
      assert_not_includes traces.to_json, user.email_address
    end
  end

  private

  def wait_for_rows(name)
    Timeout.timeout(5) { sleep 0.1 until traces("browser").any? { |row| row["name"] == name } }
  end
end
