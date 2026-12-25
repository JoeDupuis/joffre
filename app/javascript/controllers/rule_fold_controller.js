import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["hint"]

  open() {
    this.element.open = true
  }

  changed() {
    this.hintTarget.hidden = true
  }
}
