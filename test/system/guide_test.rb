require "application_system_test_case"

class GuideTest < ApplicationSystemTestCase
  test "a visitor can practise following suit and trumping without joining a game" do
    page.current_window.resize_to(390, 844)
    assert_no_difference("Game.count") do
      visit guide_path
      within(".lesson") do
        assert_points 3
        find("button[aria-label='Green 2']").click
        assert_text "You must follow suit"
        assert_points 3

        find("button[aria-label='Blue 1']").click
        assert_text "Your partner wins!"
        assert_points 9
        assert_selector ".-winner .playing-card.-blue"
        click_button "Last trick"

        assert_selector ".cards .playing-card", count: 2
        find("button[aria-label='Green 2']").click
        assert_selector ".cards .playing-card", count: 4
        assert_text "You made your bid!"
        assert_points 7
        click_button "Try again"
        assert_points 3
        assert_selector ".cards .playing-card", count: 3
        assert_no_text "You must follow suit"
      end
    end
  end

  test "the practice hand follows the language of the page" do
    visit guide_path
    click_button "FR"
    assert_text "Jouez les deux dernières levées"
    within(".lesson") do
      find("button[aria-label='Bleu 1']").click
      assert_text "Votre partenaire gagne la levée!"
      click_button "Dernière levée"
      find("button[aria-label='Vert 2']").click
      assert_text "Vous avez réussi votre mise!"
    end
  end

  private

  def assert_points(number)
    assert_selector "[data-lesson-target='points']", exact_text: number.to_s
  end
end
