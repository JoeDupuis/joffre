import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["before", "after"]
  static values = { wait: Number }

  waitValueChanged() {
    clearTimeout(this.timer)
    this.show(this.waitValue <= 0)
    if (this.waitValue > 0) this.timer = setTimeout(() => this.show(true), this.waitValue)
  }

  disconnect() {
    clearTimeout(this.timer)
  }

  show(late) {
    this.beforeTargets.forEach((element) => (element.hidden = late))
    this.afterTargets.forEach((element) => (element.hidden = !late))
  }
}
