require "application_system_test_case"

class FrontPageTest < ApplicationSystemTestCase
  setup do
    @user = User.create!(name: "Alice", email_address: "alice@joffre.test", password: "password")
  end

  teardown { page.driver.browser.execute_cdp("Emulation.setEmulatedMedia", features: []) }

  test "each card does its trick and the last one spills the deck" do
    open_front_page

    %w[blue green brown red].each do |suit|
      tap_card(suit)
      assert_selector ".slot[data-suit=#{suit}] .hair.-shown", visible: :all
      assert_no_selector ".slot[data-suit=#{suit}] .hair.-shown", visible: :all
    end

    assert_selector ".hair.-shown", visible: :all, count: 4
    assert_cards_raining
  end

  test "the Christmas hats come off like the others" do
    features(:christmas_hats).update!(everyone: true)

    %w[red-0-glasses-christmas red-0-christmas].each do |portrait|
      features(:glasses_cards).update!(everyone: portrait.include?("glasses"))
      open_front_page
      assert_selector ".slot[data-portrait=#{portrait}] .mover .hat", visible: :all

      tap_card("red")
      assert_selector ".slot[data-suit=red] .hair.-shown", visible: :all
      assert_no_selector ".slot[data-suit=red] .hair.-shown", visible: :all

      find("input[type=password]").click
      assert_eventually { hats_down == 4 }
    end
  end

  test "the cards arrive wrapped and open by themselves or with a tap" do
    Feature.named("christmas_presents").switch(true)
    visit password_session_path
    assert_selector ".gift-wrap", count: 4, visible: :all

    execute_script("document.querySelector('.slot[data-suit=red] .gift-wrap').dispatchEvent(new PointerEvent('pointerdown', { bubbles: true }))")
    assert_no_selector ".slot[data-suit=red] .gift-wrap", visible: :all
    assert_no_selector ".gift-wrap", visible: :all, wait: 10
    assert_selector ".hero .mover", count: 4

    visit password_session_path
    assert_selector ".hero.-alive"
    assert_no_selector ".gift-wrap", visible: :all
  end

  test "once open, the cards move without the page's help until someone does something" do
    open_front_page
    assert_selector ".hero.-rested"
    assert_eventually { movers_animating == 4 }

    fill_in "email_address", with: "a"
    assert_eventually { movers_animating.zero? }
    assert cards_home?
  end

  test "the sign spills the deck" do
    open_front_page

    find(".hero .wordmark").click
    assert_cards_raining
  end

  test "a thrown card comes back to the fan" do
    open_front_page
    home = slot_left("red")

    page.driver.browser.action.move_to(card("red").native).click_and_hold
      .move_by(-60, -10).move_by(-120, -30).move_by(-160, -30).release.perform

    assert_operator (left_of("red") - home).abs, :>, 40
    assert_eventually { (left_of("red") - home).abs < 25 }
  end

  test "hats cover the eyes while a password is typed" do
    open_front_page
    assert_equal 0, hats_down

    find("input[type=password]").click
    assert_eventually { hats_down == 4 }

    find("input[type=email]").click
    assert_eventually { hats_down.zero? }
  end

  test "signing in throws the hats and a refresh leaves the cards alone" do
    open_front_page
    fill_in "email_address", with: @user.email_address
    fill_in "password", with: "password"
    click_on "Sign in"
    assert_text "Welcome to Joffre"
    assert_selector ".hair.-shown", visible: :all
    assert_no_selector ".hair.-shown", visible: :all

    execute_script("document.querySelector('.hero .mover').dataset.kept = 'yes'; window.morphs = 0; document.addEventListener('turbo:morph', () => window.morphs++); Turbo.session.refresh(location.href)")
    assert_eventually { evaluate_script("window.morphs") == 1 }
    assert_selector ".hero.-alive .mover[data-kept]"

    within(".home-nav") { click_on "My Games" }
    within(".masthead") { click_on "Joffre" }
    assert_text "Welcome to Joffre"
    assert_selector ".hero.-alive .slot.-alive > .mover", count: 4
    page.go_back
    assert_selector ".masthead"
    page.go_forward
    assert_selector ".hero.-alive .slot.-alive > .mover", count: 4
  end

  test "the cards change language with the page" do
    open_front_page
    within(".hero .corner") { click_on "FR" }
    assert_selector "h1", text: "Connexion"
    assert_selector ".hero.-alive .slot.-alive > .mover", count: 4
    assert evaluate_script("document.querySelector('.slot[data-suit=blue] .playing-card > .face').src").include?("blue-0-fr")
  end

  test "reduced motion keeps the cards still" do
    page.driver.browser.execute_cdp("Emulation.setEmulatedMedia", features: [ { name: "prefers-reduced-motion", value: "reduce" } ])
    open_front_page
    assert evaluate_script("[...document.querySelectorAll('.hero .sheen')].every((sheen) => getComputedStyle(sheen).opacity === '0')")

    before = evaluate_script("document.querySelector('.slot[data-suit=red] .mover').getBoundingClientRect().top")
    sleep 0.5
    assert_equal before, evaluate_script("document.querySelector('.slot[data-suit=red] .mover').getBoundingClientRect().top")

    find(".hero .wordmark").click
    tap_card("red")
    assert_eventually { hats_down == 1 }
    assert_eventually { hats_down.zero? }
    assert_equal 0, painted
  end

  test "the page works when the card drawings cannot be read" do
    visit password_session_path
    execute_script("sessionStorage.clear()")
    page.driver.browser.execute_cdp("Network.enable")
    page.driver.browser.execute_cdp("Network.setBlockedURLs", urls: [ "*blue-0-*" ])
    visit password_session_path

    assert_selector ".hero.-dealt .slot > .playing-card", count: 4
    assert_no_selector ".hero .mover"
  ensure
    page.driver.browser.execute_cdp("Network.setBlockedURLs", urls: [])
  end

  private
    def open_front_page
      visit password_session_path
      assert_selector ".hero.-alive"
      assert_eventually { evaluate_script("document.querySelectorAll('.hero .mover.-over').length").zero? && cards_home? }
    end

    def cards_home?
      evaluate_script(<<~JS)
        [...document.querySelectorAll(".hero .slot")].every((slot) => {
          const home = slot.getBoundingClientRect()
          const card = slot.querySelector(":scope > .mover").getBoundingClientRect()
          return Math.abs(card.left - home.left) < 15 && Math.abs(card.top - home.top) < 30
        })
      JS
    end

    def movers_animating
      evaluate_script("[...document.querySelectorAll('.hero .mover')].filter((mover) => mover.getAnimations().length).length")
    end

    def card(suit)
      find(".slot[data-suit=#{suit}] > .mover")
    end

    def tap_card(suit)
      card(suit).click(x: -20, y: -30)
    end

    def left_of(suit)
      evaluate_script("document.querySelector('.slot[data-suit=#{suit}] > .mover').getBoundingClientRect().left")
    end

    def slot_left(suit)
      evaluate_script("document.querySelector('.slot[data-suit=#{suit}]').getBoundingClientRect().left")
    end

    def hats_down
      evaluate_script("[...document.querySelectorAll('.hero .hat')].filter((hat) => hat.style.translate).length")
    end

    def painted
      evaluate_script(<<~JS)
        (() => {
          const canvas = document.querySelector(".hero .shower")
          const data = canvas.getContext("2d").getImageData(0, 0, canvas.width, canvas.height).data
          let count = 0
          for (let i = 3; i < data.length; i += 4) if (data[i]) count++
          return count
        })()
      JS
    end

    def assert_cards_raining
      assert_eventually { painted > 20_000 }
      assert_eventually(8) { painted.zero? }
    end

    def assert_eventually(seconds = 5)
      deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + seconds
      until yield
        flunk "It did not happen within #{seconds} seconds" if Process.clock_gettime(Process::CLOCK_MONOTONIC) > deadline
        sleep 0.05
      end
      assert true
    end
end
