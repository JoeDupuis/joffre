import { Controller } from "@hotwired/stimulus"
import { joinNext, supported } from "call"

export default class extends Controller {
  static targets = ["option", "choice"]

  connect() {
    this.optionTarget.hidden = !supported
  }

  created({ detail }) {
    if (supported && detail.success && this.choiceTarget.checked) joinNext()
  }
}
