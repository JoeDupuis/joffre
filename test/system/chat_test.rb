require "application_system_test_case"

class ChatTest < ApplicationSystemTestCase
  setup do
    @game = games(:playing_game)
    @you, *@others = @game.ordered_players
    @partner = @others.second
    [ @you, @partner ].each { |player| player.user.update!(password: "password") }
  end

  test "a message shows over its author's seat, counts as new and opens the chat" do
    on(:partner) { open_game(@partner) }
    on(:you) { open_game(@you) }

    on(:partner) do
      find(".chat-button").click
      fill_in "Write to the table…", with: "Supper first!"
      find(".chat .send").click
      assert_selector ".message.-you", text: "Supper first!"
      assert_field "Write to the table…", with: ""
    end

    on(:you) do
      assert_selector ".chat-bubble[data-position=partner]", text: "Supper first!"
      assert_selector ".chat-button .count-badge", text: "1"
      find(".chat-bubble").click
      assert_selector ".message.-us", text: "Supper first!"
      assert_no_selector ".chat-bubble"
      assert_no_selector ".chat-button .count-badge"
      click_on "Nice one!"
      assert_selector ".message.-you", text: "Nice one!"
    end

    on(:partner) { assert_selector ".message.-us", text: "Nice one!" }
  end

  test "a bot's line shows over its seat for the players who have the switch" do
    Feature.named("bot_banter").add([ @you.user ])
    seat = @others.first
    seat.update!(user: User.create!(name: Bot::ALL_IN, bot: true, email_address: "all-in@bots.invalid", password: SecureRandom.base58(32)))
    hello = @game.messages.create!(user: @partner.user, body: "Hello")
    @you.read_messages!(hello.id)
    { partner: @partner, you: @you }.each do |screen, player|
      on(screen) do
        open_game(player)
        assert_selector ".message", text: "Hello", visible: :all
      end
    end

    Bot::Banter.say(@game, { user: seat.user, phrase: :sitting })

    on(:you) do
      assert_selector ".chat-bubble", text: "PLAYING IT SAFE!"
      assert_selector ".chat-button"
      assert_no_selector ".chat-button .count-badge"
    end
    on(:partner) { assert_no_selector ".chat-bubble" }
  end

  test "reading on one screen clears the count on the other" do
    @game.messages.create!(user: @partner.user, body: "Hello")
    on(:phone) { open_game(@you) }
    on(:you) do
      open_game(@you)
      assert_selector ".chat-button .count-badge", text: "1"
    end

    on(:phone) { find(".chat-button").click }

    on(:you) { assert_no_selector ".chat-button .count-badge" }
  end

  test "on a phone the chat covers the table and closes with a tap outside" do
    on(:you) do
      open_game(@you)
      page.driver.browser.manage.window.resize_to(500, 900)
      find(".chat-button").click
      assert_selector ".stage[inert]", visible: :all
      assert_selector ".chat"
      find(".chat-shade").click(x: 0, y: -350)
      assert_no_selector ".chat"
      assert_no_selector ".stage[inert]", visible: :all
    end
  end

  test "the chat button closes the open chat" do
    on(:you) do
      open_game(@you)
      find(".chat-button[aria-expanded=false]").click
      assert_selector ".chat"
      find(".chat-button[aria-expanded=true]").click
      assert_no_selector ".chat"
      find(".chat-button[aria-expanded=false]").click
      assert_selector ".chat"
    end
  end

  test "holding the chat button on a phone sends a reply without opening the chat" do
    on(:partner) { open_game(@partner) }
    on(:you) do
      open_game(@you)
      touch(".chat-button", "pointerdown")
      assert_selector ".quick-replies .reply", minimum: 4
      touch(".chat-button", "pointermove", over: ".quick-replies .emoji[value=laugh]")
      assert_selector ".quick-replies .emoji.-pointed[value=laugh]"
      touch(".chat-button", "pointerup", over: ".quick-replies .emoji[value=laugh]")
      execute_script "document.querySelector('.chat-button').dispatchEvent(new MouseEvent('click', { bubbles: true, detail: 1 }))"
      assert_selector ".chat-bubble.-yours", text: "😂"
      assert_no_selector ".quick-replies"
      assert_no_selector ".chat"
    end

    on(:partner) { assert_selector ".chat-bubble[data-position=partner]", text: "😂" }
  end

  test "a short tap on a phone still opens the chat" do
    on(:you) do
      open_game(@you)
      touch(".chat-button", "pointerdown")
      touch(".chat-button", "pointerup")
      find(".chat-button").click
      assert_selector ".chat"
      assert_no_selector ".quick-replies"
    end
  end

  test "a hold the phone interrupts leaves nothing over the table" do
    on(:you) do
      open_game(@you)
      touch(".chat-button", "pointerdown")
      assert_selector ".quick-replies-shade"
      touch(".chat-button", "pointercancel")
      assert_no_selector ".quick-replies-shade"
      assert_no_selector ".quick-replies"
    end
  end

  test "someone slow to play brings phrases about waiting" do
    @game.update_columns(turn_started_at: 1.minute.ago)
    waiting = @game.ordered_players.find { |player| player != @game.active_player }
    waiting.user.update!(password: "password")
    on(:you) do
      open_game(waiting)
      find(".chat-button").hover
      assert_selector ".quick-replies .reply", text: "No rush!"
    end
  end

  test "pointing at the chat button with a mouse offers replies and three in a row need a pause" do
    on(:you) do
      open_game(@you)
      3.times do |sent|
        find(".topbar").hover
        assert_no_selector ".quick-replies"
        find(".chat-button").hover
        find(".quick-replies .emoji[value=clap]").click
        assert_selector ".message.-you", count: sent + 1, visible: :all
      end
      find(".topbar").hover
      find(".chat-button").hover
      assert_selector ".quick-replies .reply:disabled", minimum: 4
      find(".chat-button").click
      assert_selector ".chat"
      assert_no_selector ".quick-replies"
    end
  end

  test "bidding offers no emojis" do
    @game.update_columns(status: Game.statuses[:bidding])
    on(:you) do
      open_game(@you)
      find(".chat-button").hover
      assert_selector ".quick-replies .reply", text: "Good luck!"
      assert_no_selector ".quick-replies .emoji"
    end
  end

  test "a message that can't be sent stays in the box" do
    on(:you) do
      open_game(@you)
      find(".chat-button").click
      execute_script "window.fetch = () => Promise.reject(new TypeError('offline'))"
      fill_in "Write to the table…", with: "Lost"
      find(".chat .send").click
      assert_selector ".chat .problem", text: "wasn't sent"
      assert_field "Write to the table…", with: "Lost"
    end
  end

  test "players talk in the waiting room" do
    @game.update_columns(status: Game.statuses[:pending])
    on(:partner) { open_game(@partner) }
    on(:you) do
      open_game(@you)
      click_on "Table talk"
      execute_script "const real = window.fetch; window.fetch = async (...request) => { await new Promise((done) => setTimeout(done, 600)); return real(...request) }"
      click_on "One minute"
      find(".chat .close").click
      assert_no_selector ".chat"
      assert_selector ".message.-you", text: "One minute", visible: :all
      assert_no_selector ".chat"
      click_on "Table talk"
      find(".chat-opener").click
      assert_no_selector ".chat"
    end

    on(:partner) do
      assert_selector ".chat-opener .count-badge", text: "1"
      click_on "Table talk"
      assert_selector ".message", text: "One minute"
      assert_no_selector ".chat-opener .count-badge"
    end
  end

  test "changing language keeps the conversation" do
    @game.messages.create!(user: @partner.user, body: "Hello")
    on(:you) do
      open_game(@you)
      assert_selector ".chat-button .count-badge", text: "1"
      find(".topbar .icon-button").click
      within("#table-menu") { click_on "FR" }
      assert_selector "#chat-title", text: "La table", visible: :all
      assert_selector ".chat-button .count-badge", text: "1"
      assert_selector ".chat", count: 1, visible: :all
      assert_selector ".message", text: "Hello", visible: :all
    end
  end

  test "chat times follow the time zone picked at the table, not the device" do
    sent_at = Time.current.in_time_zone("America/Vancouver").beginning_of_day - 1.hour
    @game.messages.create!(user: @partner.user, body: "Hello", created_at: sent_at)
    on(:you) do
      page.driver.browser.execute_cdp("Emulation.setTimezoneOverride", timezoneId: "Asia/Tokyo")
      open_game(@you)
      assert_selector ".message time", text: sent_at.in_time_zone("America/Toronto").strftime("%-l:%M"), visible: :all
      find(".topbar .icon-button").click
      within("#table-menu") { select "British Columbia (Vancouver)", from: "Time zone" }
      assert_selector ".message time", text: "11:00 p.m.", visible: :all
      assert_selector ".messages .mark", text: /Yesterday/, visible: :all
      assert_selector ".chat", count: 1, visible: :all
    end
  end

  test "the chat button appears when a person joins a table of bots" do
    others = User.where(id: @others.map(&:user_id))
    others.update_all(bot: true)
    on(:you) do
      open_game(@you)
      assert_no_selector ".chat-button"
      others.update_all(bot: false)
      @game.messages.create!(user: @partner.user, body: "Hello")
      assert_selector ".chat-button .count-badge", text: "1"
    end
  end

  test "muting someone from their seat hides what they wrote" do
    @game.messages.create!(user: @partner.user, body: "Old news")
    on(:phone) do
      open_game(@you)
      find(".chat-button").click
      assert_selector ".message", text: "Old news"
    end
    on(:you) do
      open_game(@you)
      find(".seat.-partner .about").click(x: 12, y: 20)
      assert_selector "h1", text: @partner.user.name
      click_on "Mute"
      assert_text "#{@partner.user.name} is muted."
      click_on "Back to the game"
      assert_selector ".table-app"
    end
    on(:phone) { assert_no_selector ".message", text: "Old news" }

    @game.messages.create!(user: @partner.user, body: "Hear me")
    @game.messages.create!(user: @others.first.user, body: "Hello")

    on(:you) do
      find(".chat-button").click
      assert_selector ".message", count: 1, text: "Hello"
    end

    @you.user.silences.destroy_all
    on(:phone) { assert_selector ".message", count: 3 }
  end

  test "switching the word filter off at the table shows the words" do
    @game.messages.create!(user: @partner.user, body: "oh shit")
    on(:you) do
      open_game(@you)
      find(".chat-button").click
      assert_selector ".message .text", text: "oh s***"
      find(".chat .close").click
      find(".topbar .icon-button").click
      within("#table-menu .word-filter") { click_on "Off" }
      assert_selector ".message .text", text: "oh shit", visible: :all
      assert_selector ".chat", count: 1, visible: :all
    end
  end

  private

  def touch(button, type, over: button)
    execute_script(<<~JS, find(button), type, find(over))
      const [ button, type, over ] = arguments
      const box = over.getBoundingClientRect()
      button.dispatchEvent(new PointerEvent(type, { bubbles: true, cancelable: true, pointerType: "touch", isPrimary: true, clientX: box.left + box.width / 2, clientY: box.top + box.height / 2 }))
    JS
  end

  def on(name, &)
    using_session(name, &)
  end

  def open_game(player)
    visit password_session_path
    fill_in "email_address", with: player.user.email_address
    fill_in "password", with: "password"
    click_on "Sign in"
    assert_no_current_path password_session_path
    visit game_path(@game)
    assert_selector "#game-stream[connected]", visible: :all
    assert_chat_loaded
  end

  def assert_chat_loaded
    page.document.synchronize do
      loaded = page.evaluate_script(<<~JS)
        (() => {
          const chat = document.querySelector("[data-controller~=chat]")
          return window.Stimulus.getControllerForElementAndIdentifier(chat, "chat")?.read < Infinity
        })()
      JS
      raise Capybara::ExpectationNotMet, "The chat has not loaded its messages" unless loaded
    end
  end
end
