import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static values = { key: String, read: Boolean }

  connect() {
    this.preserve = this.preserve.bind(this)
    document.addEventListener("turbo:before-morph-element", this.preserve)
    this.element.hidden = this.readValue || this.dismissed(this.keyValue)
  }

  disconnect() {
    document.removeEventListener("turbo:before-morph-element", this.preserve)
  }

  dismiss() {
    this.element.hidden = true
    try {
      localStorage.setItem(this.keyValue, "dismissed")
    } catch {}
    this.dispatch("dismissed")
  }

  dismissed(key) {
    try {
      return localStorage.getItem(key) === "dismissed"
    } catch {
      return false
    }
  }

  preserve(event) {
    const { newElement } = event.detail
    if (event.target !== this.element) return
    if (newElement?.dataset.controller !== this.identifier) return

    const key = newElement.dataset.roundResultKeyValue
    const read = newElement.dataset.roundResultReadValue === "true"
    newElement.hidden = read || (key === this.keyValue ? this.element.hidden : this.dismissed(key))
  }
}
