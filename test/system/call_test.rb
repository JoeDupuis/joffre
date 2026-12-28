require "application_system_test_case"

class CallTest < ApplicationSystemTestCase
  HEARS = "import('call').then(({ state }) => arguments[0](state().people.filter(({ connected }) => connected).length))"

  def self.expected_seconds(_test)
    4
  end

  VOICE = <<~JS
    navigator.mediaDevices.getUserMedia = async () => {
      const context = new AudioContext()
      const voice = context.createOscillator()
      const microphone = context.createMediaStreamDestination()
      voice.connect(microphone)
      voice.start()
      return microphone.stream
    }
  JS

  setup do
    @game = games(:playing_game)
    @players = @game.ordered_players
    @you, @left, @partner = @players
    @players.each { |player| player.user.update!(password: "password") }
  end

  test "players join, mute and leave a call the whole table hears" do
    [ @you, @left, @partner ].each { |player| on(player) { open_game(player) } }

    on(@you) { join_call }
    on(@left) do
      assert_selector ".call-bar", text: "#{@you.user.name}\non a voice call"
      join_call
    end
    on(@partner) do
      execute_script VOICE
      join_call
    end

    [ @you, @left, @partner ].each { |player| on(player) { assert_hears 2 } }

    on(@you) do
      assert_selector ".seat.-left[data-call]"
      assert_selector ".seat.-partner[data-call=talking]"
      assert_no_selector ".seat.-right[data-call]"
      find(".call-bar .mute").click
      assert_selector ".call-bar .mute.-off"
    end

    on(@partner) do
      assert_selector ".seat.-partner[data-call=off]"
      click_on "Hang up"
      assert_no_selector ".table-app.-in-call"
    end

    on(@you) do
      assert_no_selector ".seat.-partner[data-call]"
      assert_hears 1
    end
  end

  test "a muted player is silent in the call, there and on other pages" do
    [ @you, @left ].each do |player|
      on(player) do
        open_game(player)
        execute_script VOICE if player == @left
        join_call
      end
    end

    on(@you) do
      assert_hears 1
      assert_equal [ false ], silent_voices
      find(".seat.-left .about").click(x: 12, y: 20)
      click_on "Mute"
      assert_text "is muted"
      assert_hears 1
      assert_equal [ true ], silent_voices
      click_on "Unmute"
      assert_text "is no longer muted"
      assert_equal [ false ], silent_voices

      @you.user.silence!(@left.user)
      Timeout.timeout(5) { sleep 0.1 until silent_voices == [ true ] }
    end
  end

  test "a call goes on when the game starts" do
    @game.update_columns(status: Game.statuses[:pending])
    [ @you, @left ].each do |player|
      on(player) do
        open_game(player)
        find(".lobby-call:enabled").click
        assert_button "Hang up"
      end
    end
    on(@you) { assert_hears 1 }

    @game.update!(status: :playing)

    on(@you) do
      assert_selector ".table-app.-in-call"
      sleep 3.5
      assert_hears 1
      assert_selector ".seat.-left[data-call]"
    end
  end

  test "a call goes on in the games list and can be muted and left there" do
    [ @you, @left ].each do |player|
      on(player) do
        open_game(player)
        join_call
      end
    end

    on(@you) do
      assert_selector ".call-bar.-with", text: @left.user.name
      go_to_games
      within ".call-bar" do
        assert_text @game.name
        assert_text "In the call: #{@left.user.name}"
      end
      sleep 3.5
      assert_hears 1
      click_on "Friends"
      assert_current_path friendships_path
      assert_hears 1
      find(".call-bar .mute").click
      assert_selector ".call-bar .mute.-off"
    end
    on(@left) { assert_selector ".seat.-right[data-call=off]" }

    on(@you) do
      find(".call-bar .back").click
      assert_selector ".table-app.-in-call"
      assert_selector ".call-bar .mute.-off"
      assert_no_selector ".call-bar .back[href]"
      assert_hears 1
      go_to_games
      within(".call-bar") { find(".leave").click }
      assert_no_selector ".call-bar"
    end
    on(@left) { assert_no_selector ".seat[data-call]" }
  end

  test "a call goes on at another table until the player joins the call there" do
    other = create_game(@you.user, "Other table")
    [ @you, @left ].each do |player|
      on(player) do
        open_game(player)
        join_call
      end
    end

    on(@you) do
      go_to_games
      click_on other.name
      assert_selector ".lobby-call"
      assert_selector ".call-bar", text: @game.name
      assert_hears 1
      find(".lobby-call:enabled").click
      assert_selector ".game-page.-in-call"
      assert_no_selector ".call-bar .back[href]"
      assert_text "Waiting for the others to join"
    end
    on(@left) { assert_no_selector ".seat[data-call]" }
  end

  test "going back to the call's table cancels a move to another table" do
    other = create_game(@you.user, "Other table")
    on(@you) do
      open_game(@you)
      join_call
      visit_softly game_path(other)
      hold_requests
      find(".lobby-call:enabled").click
      find(".call-bar .back").click
      assert_selector ".table-app.-in-call"
      execute_script "window.answer()"
      sleep 0.5
      assert_selector ".table-app.-in-call"
      assert_no_selector ".call-bar .back[href]"
    end
  end

  test "hanging up cancels a move to another table without an error" do
    other = create_game(@you.user, "Other table")
    on(@you) do
      open_game(@you)
      join_call
      visit_softly game_path(other)
      hold_requests
      find(".lobby-call:enabled").click
      find(".call-bar .leave").click
      execute_script "window.answer()"
      sleep 0.5
      assert_no_text "The call didn't start"
      assert_selector ".lobby-call:enabled"
      assert_not in_call?
    end
  end

  test "a muted player stays muted at another table" do
    other = create_game(@you.user, "Other table")
    on(@you) do
      open_game(@you)
      join_call
      visit_softly game_path(other)
      find(".call-bar .mute").click
      find(".lobby-call:enabled").click
      assert_selector ".game-page.-in-call"
      assert_selector ".call-bar .mute.-off"
    end
  end

  test "the bar at the table offers to join the others and can be put away" do
    [ @you, @left ].each { |player| on(player) { open_game(player) } }
    on(@you) { assert_selector ".call-button", text: "Call" }
    on(@left) { join_call }

    on(@you) do
      within ".call-bar" do
        assert_text @left.user.name
        assert_text "on a voice call"
        find(".close").click
      end
      assert_no_selector ".call-bar"
      assert_selector ".call-button", text: "Join the call"
    end
    on(@left) { click_on "Hang up" }
    on(@you) { assert_selector ".call-button", exact_text: "Call" }

    on(@left) { join_call }
    on(@you) do
      within(".call-bar") { click_on "Join" }
      assert_hears 1
      assert_no_selector ".call-button"
    end
  end

  test "the call ends by itself once everyone else has left" do
    [ @you, @left ].each { |player| on(player) { open_game(player); join_call } }
    on(@you) { assert_hears 1 }
    on(@left) { click_on "Hang up" }

    on(@you) do
      assert_text "Waiting for the others to join"
      sleep 1.2
      let_pass 40
      sleep 1.5
      assert in_call?
      let_pass 30
      assert_selector ".call-bar.-ended", text: "nobody else was on it"
      assert_not in_call?
      find(".call-bar .close").click
      assert_no_selector ".call-bar"
      assert_selector ".call-button"
    end
  end

  test "someone who calls first is given ten minutes for the others to join" do
    on(@you) do
      open_game(@you)
      join_call
      let_pass 590
      sleep 1.5
      assert in_call?
      go_to_games
      let_pass 20
      assert_selector ".call-bar.-ended", text: "nobody else was on it"
      assert_not in_call?
    end
  end

  test "a silent call asks who is still there and hangs up without an answer" do
    [ @you, @left ].each { |player| on(player) { open_game(player); join_call } }
    on(@you) do
      assert_hears 1
      sleep 1.2
      assert_no_selector ".call-question"
      silence_everyone
      let_pass 610
      within(".call-question") do
        assert_text "Nobody has talked for 10 minutes."
        click_on "Stay on the call"
      end
      assert_no_selector ".call-question"
      assert in_call?

      let_pass 610
      assert_selector ".call-question"
      let_pass 70
      assert_no_selector ".call-question"
      assert_selector ".call-bar.-ended", text: "you didn't answer"
      assert_not in_call?
    end
  end

  test "talking again answers the question about the silence" do
    [ @you, @left ].each { |player| on(player) { open_game(player); join_call } }
    on(@you) do
      assert_hears 1
      silence_everyone
      let_pass 610
      assert_selector ".call-question"
      execute_script "RTCRtpReceiver.prototype.getSynchronizationSources = () => [ { audioLevel: 0.5 } ]"
      assert_no_selector ".call-question"
      assert in_call?
    end
  end

  test "a call left alone for half an hour asks, even with noise" do
    [ @you, @left ].each { |player| on(player) { open_game(player); join_call } }
    on(@you) do
      assert_hears 1
      execute_script "RTCRtpReceiver.prototype.getSynchronizationSources = () => [ { audioLevel: 0.5 } ]"
      let_pass 1200
      sleep 1.5
      assert_no_selector ".call-question"
      let_pass 610
      assert_selector ".call-question", text: "You haven't touched Joffre for 30 minutes."
      within(".call-question") { click_on "Hang up" }
      assert_no_selector ".call-question"
      assert_not in_call?
    end
  end

  test "people talking with the page in the background aren't cut off" do
    [ @you, @left ].each { |player| on(player) { open_game(player); join_call } }
    on(@you) do
      assert_hears 1
      execute_script <<~JS
        RTCRtpReceiver.prototype.getSynchronizationSources = () => [ { audioLevel: 0.5 } ]
        Object.defineProperty(document, "hidden", { get: () => window.away, configurable: true })
        window.away = true
      JS
      let_pass 1900
      sleep 1.5
      assert_no_selector ".call-question"
      let_pass 5500
      assert_selector ".call-question"
    end
  end

  test "asks after five minutes away when the app can show the question, then waits half an hour" do
    [ @you, @left ].each { |player| on(player) { open_game(player); join_call } }
    on(@you) do
      assert_hears 1
      execute_script <<~JS
        window.told = []
        window.joffreCall = { asks: true, show: (call) => window.told.push(call) }
        RTCRtpReceiver.prototype.getSynchronizationSources = () => [ { audioLevel: 0.5 } ]
        Object.defineProperty(document, "hidden", { get: () => window.away, configurable: true })
        window.away = true
        document.dispatchEvent(new Event("visibilitychange"))
      JS
      let_pass 240
      sleep 1.5
      assert_no_selector ".call-question"
      let_pass 70
      assert_selector ".call-question"
      assert_equal [ "Still on the call?", "Stay on the call", 1 ], evaluate_script("[ window.told.at(-1).title, window.told.at(-1).stay, window.told.at(-1).rings ]")
      let_pass 31
      Timeout.timeout(5) { sleep 0.1 until evaluate_script("window.told.at(-1).rings") == 2 }

      execute_script "window.dispatchEvent(new Event('joffre:stay'))"
      assert_no_selector ".call-question"
      let_pass 1700
      sleep 1.5
      assert_no_selector ".call-question"
      let_pass 110
      assert_selector ".call-question"

      execute_script "window.away = false; document.dispatchEvent(new Event('visibilitychange'))"
      assert_no_selector ".call-question"
      assert in_call?
    end
  end

  test "a table without the call leaves another tab's alert alone" do
    on(@you) do
      open_game(@you)
      execute_script <<~JS
        window.asked = 0
        navigator.serviceWorker.getRegistration = async () => ({ getNotifications: async () => { window.asked += 1; return [] } })
        Object.defineProperty(Notification, "permission", { value: "granted", configurable: true })
        Object.defineProperty(document, "hidden", { get: () => true, configurable: true })
        document.dispatchEvent(new Event("visibilitychange"))
      JS
      sleep 0.5
      assert_equal 0, evaluate_script("window.asked")
    end
  end

  test "the call can be hung up over the results and asks ten minutes after the game" do
    [ @you, @left ].each { |player| on(player) { open_game(player); join_call } }
    @game.update_columns(status: Game.statuses[:done])
    on(@you) do
      visit_softly game_path(@game)
      assert_selector "#game-over"
      assert_selector ".call-bar.-with"
      assert_hears 1
      sleep 1.5
      execute_script "RTCRtpReceiver.prototype.getSynchronizationSources = () => [ { audioLevel: 0.5 } ]"
      let_pass 610
      assert_selector ".call-question", text: "The game is over."
      click_on "Stay on the call"
      let_pass 610
      sleep 1.5
      assert_no_selector ".call-question"
      find(".call-bar .leave").click
      assert_not in_call?
    end
  end

  test "the phone's own Hang up button ends the call" do
    on(@you) do
      open_game(@you)
      execute_script "window.told = []; window.joffreCall = { show: (call) => window.told.push(call) }"
      join_call
      assert_equal "Your call is still on", evaluate_script("window.told.at(-1).title")
      execute_script "window.dispatchEvent(new Event('joffre:hang-up'))"
      assert_no_selector ".table-app.-in-call"
      assert_nil evaluate_script("window.told.at(-1)")
    end
  end

  test "the browser's alert hangs up while the page is hidden" do
    on(@you) do
      open_game(@you)
      execute_script <<~JS
        window.shown = []
        const registration = { pushManager: { getSubscription: async () => ({}) }, showNotification: async (title, options) => window.shown.push({ title, ...options }), getNotifications: async () => [ { close: () => window.shown.push("closed") } ] }
        navigator.serviceWorker.getRegistration = async () => registration
        Object.defineProperty(Notification, "permission", { value: "granted", configurable: true })
        Object.defineProperty(document, "hidden", { get: () => window.away, configurable: true })
      JS
      join_call
      execute_script "window.away = true; document.dispatchEvent(new Event('visibilitychange'))"
      Timeout.timeout(5) { sleep 0.1 until evaluate_script("window.shown.at(-1)?.actions?.[0].action") == "hang-up" }
      execute_script "navigator.serviceWorker.dispatchEvent(new MessageEvent('message', { data: { hangUp: true } }))"
      Timeout.timeout(5) { sleep 0.1 until evaluate_script("window.shown.at(-1)") == "closed" }
      assert_not in_call?
    end
  end

  test "a call with only bots can be hung up at the table" do
    @players.without(@you).each { |player| @game.replace_player!(player, Bot.free_for(@game)) }
    on(@you) do
      open_game(@you)
      assert_no_selector ".chat-button"
      execute_script "import('call').then(({ join }) => join())"
      assert_no_selector ".call-button"
      click_on "Hang up"
      assert_no_selector ".table-app.-in-call"
    end
  end

  test "opening a game from an alert keeps the call" do
    on(@you) do
      open_game(@you)
      join_call
      go_to_games
      execute_script <<~JS
        const { port1, port2 } = new MessageChannel()
        port1.onmessage = ({ data }) => window.told = data
        navigator.serviceWorker.dispatchEvent(new MessageEvent("message", { data: { visit: "#{game_path(games(:bidding_game))}" }, ports: [ port2 ] }))
      JS
      assert_current_path game_path(games(:bidding_game))
      assert_selector ".call-bar"
      assert_equal "visiting", evaluate_script("window.told")
    end
  end

  test "signing out ends the call" do
    on(@you) do
      open_game(@you)
      join_call
      go_to_games
      assert_selector ".call-bar"
      sign_out
      assert_not in_call?
    end
  end

  test "a new game can start with a call" do
    on(@you) do
      open_game(@you)
      visit new_game_path
      start_game_with_call "Family night"
      assert_selector ".game-page.-in-call"
      assert_text "Waiting for the others to join"
    end
    game = Game.find_by!(name: "Family night")
    game.players.create!(user: @left.user)

    on(@left) do
      @game = game
      open_game(@left)
      assert_text "In the call: #{@you.user.name}"
      find(".lobby-call:enabled").click
      assert_hears 1
    end
    on(@you) { assert_hears 1 }
  end

  test "a new game starts without a call unless asked" do
    on(@you) do
      open_game(@you)
      visit new_game_path
      fill_in "Name", with: "Quiet night"
      click_on "Create Game"
      assert_selector ".lobby-call", text: "Start a voice call"
      assert_no_selector ".-in-call"
    end
  end

  test "a player in a call still sees who is in another table's call" do
    other = create_game(@you.user, "Other table")
    other.players.create!(user: @left.user)
    on(@left) do
      open_game(@left, other)
      find(".lobby-call:enabled").click
      assert_selector ".-in-call"
    end

    on(@you) do
      open_game(@you)
      join_call
      visit_softly game_path(other)
      assert_selector ".call-bar"
      assert_selector ".lobby-call", text: "In the call: #{@left.user.name}"
    end
  end

  test "a call that can't move to another table stays where it is" do
    other = create_game(@you.user, "Other table")
    [ @you, @left ].each { |player| on(player) { open_game(player); join_call } }

    on(@you) do
      visit_softly game_path(other)
      assert_selector ".call-bar"
      execute_script "window.fetch = () => Promise.reject(new TypeError('offline'))"
      find(".lobby-call:enabled").click
      assert_text "The call didn't start"
      assert_selector ".call-bar .mute"
      assert_selector ".call-bar .leave"
      find(".call-bar .close").click
      assert_selector ".call-bar", text: @game.name
      assert_hears 1
    end
  end

  test "signing out while the microphone is being asked for keeps it off" do
    on(@you) do
      open_game(@you)
      hold_microphone
      find(".call-button:enabled").click
      sign_out
      release_microphone
      assert_equal "ended", evaluate_async_script("window.asking.then((stream) => setTimeout(arguments[0], 300, stream.getTracks()[0].readyState))")
      assert_not in_call?
    end
  end

  test "a new game's call replaces one still waiting for the microphone" do
    on(@you) do
      open_game(@you)
      hold_microphone
      find(".call-button:enabled").click
      visit_softly new_game_path
      start_game_with_call "Family night"
      release_microphone
      assert_selector ".game-page.-in-call"
      assert_no_selector ".call-bar .back[href]"
    end
  end

  test "asking for a call after the session ended doesn't start one in another game" do
    on(@you) do
      open_game(@you)
      visit new_game_path
      @you.user.sessions.destroy_all
      start_game_with_call "Family night"
      assert_current_path new_session_path
      visit_softly password_session_path
      fill_in "email_address", with: @you.user.email_address
      fill_in "password", with: "password"
      click_on "Sign in"
      assert_no_current_path password_session_path
      visit_softly game_path(@game)
      assert_selector ".table-app"
      sleep 0.5
      assert_not in_call?
    end
  end

  test "a player who lost their seat while offline leaves the call" do
    on(@you) do
      open_game(@you)
      join_call
      go_to_games
      assert_selector ".call-bar"
      evaluate_async_script("import('@hotwired/turbo-rails').then(async ({ cable }) => { (await cable.getConsumer()).disconnect(); arguments[0]() })")
      @game.players.find(@you.id).destroy!
      execute_script("import('@hotwired/turbo-rails').then(async ({ cable }) => (await cable.getConsumer()).connect())")
      assert_no_selector ".call-bar"
      assert_not in_call?
    end
  end

  test "says so when the microphone stops away from the table" do
    on(@you) do
      open_game(@you)
      execute_script <<~JS
        const ask = navigator.mediaDevices.getUserMedia.bind(navigator.mediaDevices)
        navigator.mediaDevices.getUserMedia = (...args) => window.asking = ask(...args)
      JS
      join_call
      go_to_games
      execute_script <<~JS
        navigator.mediaDevices.getUserMedia = () => Promise.reject(new DOMException("no", "NotReadableError"))
        window.asking.then((stream) => stream.getTracks().forEach((track) => { track.stop(); track.dispatchEvent(new Event("ended")) }))
      JS
      assert_selector ".call-bar.-problem", text: "your microphone stopped"
      find(".call-bar .close").click
      assert_no_selector ".call-bar"
    end
  end

  test "the chat can be closed at another table during a call" do
    on(@you) do
      open_game(@you)
      join_call
      visit_softly game_path(games(:bidding_game))
      assert_selector ".call-bar"
      [ [ 1400, 1400 ], [ 800, 560 ], [ 500, 900 ] ].each do |size|
        current_window.resize_to(*size)
        find(".chat-button").click if page.has_selector?(".chat[hidden]", visible: :all, wait: 0.5)
        find(".chat .close").click
        assert_no_selector ".chat"
        assert_selector ".call-bar"
      end
    end
  end

  test "joining on another device moves the call there" do
    using_session(:phone) do
      open_game(@you)
      join_call
    end
    using_session(:computer) do
      open_game(@you)
      join_call
      assert_button "Hang up"
    end

    using_session(:phone) { assert_no_selector ".-in-call" }
  end

  test "a dropped connection to the server doesn't cut the voices" do
    [ @you, @left ].each do |player|
      on(player) do
        open_game(player)
        join_call
      end
    end
    on(@you) { assert_hears 1 }

    on(@left) do
      evaluate_async_script <<~JS
        const done = arguments[0]
        import("@hotwired/turbo-rails").then(async ({ cable }) => { (await cable.getConsumer()).connection.reopen(); done() })
      JS
    end

    on(@you) do
      20.times do
        assert_selector ".seat.-left[data-call]", wait: 0
        sleep 0.1
      end
      assert_hears 1
    end
  end

  test "a player who loses their seat leaves the call" do
    [ @you, @left ].each do |player|
      on(player) do
        open_game(player)
        join_call
      end
    end
    on(@you) { assert_hears 1 }

    @game.replace_player!(@left, Bot.free_for(@game))

    on(@you) do
      assert_hears 0
      assert_text "Waiting for the others to join"
    end
  end

  test "the microphone is let go when the call can't start" do
    on(@you) do
      open_game(@you)
      execute_script <<~JS
        const ask = navigator.mediaDevices.getUserMedia.bind(navigator.mediaDevices)
        navigator.mediaDevices.getUserMedia = (...args) => window.asking = ask(...args)
        const send = window.fetch
        window.fetch = (...args) => String(args[0]).endsWith("/call") ? Promise.reject(new TypeError("offline")) : send(...args)
      JS
      find(".call-button:enabled").click
      assert_text "The call didn't start"
      assert_equal "ended", evaluate_async_script("window.asking.then((stream) => setTimeout(arguments[0], 0, stream.getTracks()[0].readyState))")
    end
  end

  test "an iPhone switches its sound to recording before asking for the microphone" do
    on(@you) do
      open_game(@you)
      act_like_an_iphone
      join_call
      assert_equal "play-and-record", evaluate_script("navigator.audioSession.type")
      click_on "Hang up"
      assert_selector ".call-button:enabled"
      assert_equal "ambient", evaluate_script("navigator.audioSession.type")
    end
  end

  test "an iPhone goes back to its usual sound when the call can't start" do
    on(@you) do
      open_game(@you)
      act_like_an_iphone
      execute_script "window.fetch = () => Promise.reject(new TypeError('offline'))"
      find(".call-button:enabled").click
      assert_text "The call didn't start"
      assert_equal "ambient", evaluate_script("navigator.audioSession.type")
    end
  end

  test "says what to do when the microphone is refused" do
    on(@you) do
      open_game(@you)
      execute_script "navigator.mediaDevices.getUserMedia = () => Promise.reject(new DOMException('no', 'NotAllowedError'))"
      find(".call-button:enabled").click
      assert_text "Allow it in your browser's settings"
      assert_selector ".call-button:enabled"
    end
  end

  private

  def silent_voices
    evaluate_async_script "import('call').then(({ state }) => arguments[0](state().people.map(({ silenced }) => silenced)))"
  end

  def go_to_games
    visit_softly games_path
    assert_selector "h1", text: "My Games"
  end

  def visit_softly(path)
    execute_script "import('@hotwired/turbo-rails').then(({ Turbo }) => Turbo.visit('#{path}'))"
    assert_current_path path
  end

  def start_game_with_call(name)
    fill_in "Name", with: name
    check "Start a voice call"
    click_on "Create Game"
  end

  def sign_out
    execute_script <<~JS
      const form = document.createElement("form")
      form.method = "post"
      form.action = "/session"
      form.innerHTML = '<input name="_method" value="delete">'
      document.body.append(form)
      form.requestSubmit()
    JS
    assert_current_path new_session_path
    assert_field "email_address"
  end

  def in_call?
    evaluate_async_script("import('call').then(({ state }) => arguments[0](state().inCall))")
  end

  def act_like_an_iphone
    execute_script <<~JS
      const ask = navigator.mediaDevices.getUserMedia.bind(navigator.mediaDevices)
      Object.defineProperty(navigator, "audioSession", { value: { type: "ambient" }, configurable: true })
      navigator.mediaDevices.getUserMedia = (...args) => {
        if ([ "auto", "play-and-record" ].includes(navigator.audioSession.type)) return ask(...args)

        return Promise.reject(new DOMException("AudioSession category is not compatible with audio capture.", "InvalidStateError"))
      }
    JS
  end

  def hold_microphone
    execute_script <<~JS
      const ask = navigator.mediaDevices.getUserMedia.bind(navigator.mediaDevices)
      const allowed = new Promise((resolve) => window.allow = resolve)
      navigator.mediaDevices.getUserMedia = (...args) => window.asking = allowed.then(() => ask(...args))
    JS
  end

  def hold_requests
    execute_script <<~JS
      const send = window.fetch
      const allowed = new Promise((resolve) => window.answer = resolve)
      window.fetch = (...args) => String(args[0]).endsWith("/call") ? allowed.then(() => send(...args)) : send(...args)
    JS
  end

  def release_microphone
    execute_script "window.allow()"
  end

  def create_game(user, name)
    Game.with_usual_rules(user).tap do |game|
      game.name = name
      game.players.build(user:, owner: true, dealer: true)
      game.save!
    end
  end

  def let_pass(seconds)
    execute_script <<~JS, seconds * 1000
      const clock = performance.now.bind(performance)
      const extra = arguments[0]
      performance.now = () => clock() + extra
    JS
  end

  def silence_everyone
    execute_script <<~JS
      RTCRtpReceiver.prototype.getSynchronizationSources = () => []
      RTCPeerConnection.prototype.getStats = async () => new Map()
    JS
  end

  def on(player, &)
    using_session(player.id, &)
  end

  def join_call
    find(".call-button:enabled").click
    assert_button "Hang up"
  end

  def assert_hears(count)
    deadline = 10.seconds.from_now
    heard = nil
    until (heard = evaluate_async_script(HEARS)) == count
      flunk "hears #{heard} players instead of #{count}" if Time.current > deadline
      sleep 0.1
    end
  end

  def open_game(player, game = @game)
    visit password_session_path
    fill_in "email_address", with: player.user.email_address
    fill_in "password", with: "password"
    click_on "Sign in"
    assert_no_current_path password_session_path
    visit game_path(game)
    assert_selector "#game-stream[connected]", visible: :all
  end
end
