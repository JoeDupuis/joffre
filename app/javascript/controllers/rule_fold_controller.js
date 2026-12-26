import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["bid", "score", "time", "strategy", "option"]

  connect() {
    this.refresh()
  }

  open() {
    this.element.open = true
  }

  refresh() {
    const fields = this.element.closest("form").elements
    this.bidTarget.textContent = fields["game[minimum_bid]"].value
    this.scoreTarget.textContent = fields["game[max_score]"].value || "–"
    this.timeTarget.textContent = fields["game[turn_limit]"].selectedOptions[0].textContent

    for (const label of this.strategyTargets) {
      label.hidden = label.dataset.strategy !== fields["game[all_players_pass_strategy]"].value
    }
    for (const label of this.optionTargets) {
      label.hidden = !fields.namedItem(`game_${label.dataset.rule}`).checked
    }
  }
}
