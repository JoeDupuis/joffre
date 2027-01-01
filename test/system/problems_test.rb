require "application_system_test_case"

class ProblemsTest < ApplicationSystemTestCase
  setup do
    @game = games(:playing_game)
    @you = players(:playing_game_player_one)
    @you.user.update!(password: "password", locale: "en")
    visit password_session_path
    fill_in "email_address", with: @you.user.email_address
    fill_in "password", with: "password"
    find("input[type=submit]").click
    assert_selector ".settings-link"
    visit game_path(@game)
    assert_selector "#game-stream[connected]", visible: :all
  end

  test "crashes and broken promises in the app's own code are saved with a readable stack" do
    run_on_page <<~JS
      const stack = (name) => `TypeError: ${name}\\n    at broken (${location.origin}/assets/controllers/hand_controller-0a1b2c3d.js:12:3)`
      const failure = (name, frames) => Object.assign(new TypeError(name), { stack: frames || stack(name) })
      setTimeout(() => { throw failure("thrown") })
      Promise.reject(failure("rejected"))
      console.error("Error connecting controller", failure("logged"))
      Promise.reject(failure("extension", "TypeError: extension\\n at x (chrome-extension://abc/x.js:1:1)"))
      Promise.reject(new TypeError("Failed to fetch"))
      Promise.reject(new DOMException("stopped", "AbortError"))
    JS

    wait_for_reports(3)
    assert_equal %w[ logged rejected thrown ], ErrorReport.pluck(:message).sort
    report = ErrorReport.last
    assert_match "at broken (controllers/hand_controller.js:12:3)", report.backtrace
    assert_equal [ @you.user, @game ], [ report.latest_event.user, report.latest_event.game ]
    assert_includes report.latest_event.steps.map(&:last), "page /games/#{@game.id}"
  end

  test "a move that never arrives is saved with the taps before it" do
    execute_script <<~JS
      const send = window.fetch
      window.fetch = (...args) => String(args[0]).endsWith("/plays") ? Promise.reject(new TypeError("Failed to fetch")) : send(...args)
    JS
    first(".hand .slot.-playable").click

    wait_for_reports(1)
    report = ErrorReport.last
    assert_equal "Move not sent", report.error_class
    assert report.latest_event.steps.any? { |_, step| step.start_with?("tap button.slot") }, report.latest_event.steps.inspect
  end

  test "a refused request is saved once with its address" do
    execute_script "fetch('/nowhere/1?token=abc'); fetch('/nowhere/1?token=abc')"

    wait_for_reports(1)
    assert_equal [ "Request answered 404", "GET /nowhere/1", 1 ], ErrorReport.last.then { |report| [ report.error_class, report.message, report.occurrences ] }
  end

  test "a page that is open when maintenance starts loads again, without a report" do
    Rails::HealthController.define_method(:announce_maintenance) { response.set_header("X-Joffre-Maintenance", "on") }
    Rails::HealthController.after_action(:announce_maintenance)
    execute_script "window.stale = true; fetch('/up')"

    50.times { evaluate_script("window.stale === undefined") ? break : sleep(0.1) }
    assert_nil evaluate_script("window.stale")
    assert_equal 0, ErrorReport.count
  ensure
    Rails::HealthController.skip_after_action(:announce_maintenance)
  end

  test "a problem that could not be sent goes out on the next page" do
    execute_script <<~JS
      localStorage.setItem("joffre:problems", JSON.stringify([ { at: Date.now() - 90000, name: "Move not sent", message: "/plays", page: "/games/#{@game.id}" } ]))
    JS
    visit settings_path

    wait_for_reports(1)
    assert_operator ErrorReport.last.latest_event.created_at, :<, 80.seconds.ago
    assert_nil evaluate_script("localStorage.getItem('joffre:problems')")
  end

  test "a player says what went wrong from the table" do
    code = find(".table-reference")["data-screen-code"]
    find(".topbar [data-action='table#openMenu']").click
    within("#table-menu") { click_on "Feedback" }
    fill_in "message", with: "The cards jumped"
    click_on "Send"

    assert_text "Thank you! We got it."
    assert_selector "#table-felt"
    report = ErrorReport.sole
    assert_equal [ "The cards jumped", code ], [ report.message, report.latest_event.screen_code ]
    assert report.latest_event.steps.any? { |_, step| step.include?("table#openMenu") }
  end

  test "a player adds a screenshot, changes their mind, then sends another kind of picture" do
    visit new_problem_path
    attach_screenshot("words.png", "not a picture")
    assert_text "We couldn't open that picture."

    attach_screenshot("table.png", picture)
    assert_selector ".screenshot-field .picture"
    click_on "Remove"
    assert_no_selector ".screenshot-field .picture"

    attach_screenshot("table.png", picture)
    assert_selector ".screenshot-field .picture"
    click_on "Back to Settings"
    assert_current_path settings_path
    go_back
    assert_text "Add a screenshot"
    assert_no_selector ".screenshot-field .picture"

    execute_script <<~JS
      const draw = HTMLCanvasElement.prototype.toBlob
      HTMLCanvasElement.prototype.toBlob = function (...args) { setTimeout(() => draw.apply(this, args), 1000) }
    JS
    attach_screenshot("table.gif", Base64.decode64("R0lGODdhAQABAIAAAP///wAAACwAAAAAAQABAAACAkQBADs="))
    assert_no_text "We couldn't open that picture."
    click_on "Send"

    assert_text "Thank you! We got it."
    assert Screenshot.sole.image.start_with?("\xFF\xD8".b)

    @you.user.update!(admin: true)
    visit player_comments_path
    find(".screenshot-view .open").click
    assert_selector ".picture-dialog .photo"
    within(".picture-dialog") { click_on "Close" }
    assert_no_selector ".picture-dialog"
  end

  test "a comment carries the code that was on the screen when the form was opened" do
    page.driver.browser.manage.window.resize_to(1400, 1400)
    seen = ScreenCode.write(@game.id, 1, 6)
    %w[ #table-menu .feedback-corner ].each do |place|
      visit game_path(@game)
      assert_selector "#game-stream[connected]", visible: :all
      execute_script <<~JS, place, seen
        document.querySelector("[data-screen-code]").dataset.screenCode = arguments[1]
        document.querySelector(`${arguments[0]} a[data-feedback-link], ${arguments[0]}[data-feedback-link]`).click()
      JS
      click_on "Send"

      assert_text "Thank you! We got it."
      assert_equal seen, ErrorReport.last.latest_event.screen_code, place
    end
  end

  test "the corner button opens the form from the table on a computer and stays off the table on phones" do
    page.driver.browser.manage.window.resize_to(500, 900)
    assert_no_selector ".feedback-corner"
    page.driver.browser.manage.window.resize_to(1400, 1400)
    find(".topbar [data-action='table#openMenu']").click
    assert_no_selector ".feedback-corner"
    find("#table-menu .close").click
    find(".feedback-corner").click
    fill_in "message", with: "Bigger cards"
    click_on "Send"

    assert_text "Thank you! We got it."
    assert_selector "#table-felt"
    assert_equal "Bigger cards", ErrorReport.sole.message
  end

  test "on a phone every screen scrolls clear of the corner button" do
    page.driver.browser.manage.window.resize_to(500, 800)
    [ root_path, games_path, friendships_path, settings_path ].each do |path|
      visit path
      assert_selector ".feedback-corner"
      execute_script "window.scrollTo(0, document.documentElement.scrollHeight)"
      covered = evaluate_script(<<~JS)
        (() => {
          const button = document.querySelector(".feedback-corner").getBoundingClientRect()
          return [...document.querySelectorAll("main *")].filter((element) => {
            const box = element.getBoundingClientRect()
            return element.children.length === 0 && box.width > 0 && box.bottom > button.top && box.right > button.left
          }).map((element) => element.outerHTML)
        })()
      JS
      assert_empty covered, path
    end
  end

  test "a refreshed page still knows its live connection is up" do
    visit game_path(games(:one))
    assert_selector "#game-stream[connected]", visible: :all
    execute_script "document.addEventListener('turbo:render', () => { window.refreshed = true }); Turbo.session.refresh(location.href)"
    30.times { evaluate_script("window.refreshed") ? break : sleep(0.1) }

    assert evaluate_script("window.refreshed")
    assert_selector "#game-stream[connected]", visible: :all, wait: 0
  end

  private

  def attach_screenshot(name, bytes)
    path = Rails.root.join("tmp", name)
    path.binwrite(bytes)
    attach_file "screenshot", path, make_visible: true
  ensure
    path.delete if path.exist?
  end

  def run_on_page(code)
    execute_script "document.body.append(Object.assign(document.createElement('script'), { textContent: arguments[0] }))", code
  end

  def wait_for_reports(count)
    30.times { ErrorReport.count >= count ? break : sleep(0.1) }
    sleep 0.3
    assert_equal count, ErrorReport.count, ErrorReport.pluck(:error_class, :message).inspect
  end
end
