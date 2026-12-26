import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["timer"]
  static values = { key: String, read: Boolean, time: Number }

  connect() {
    this.preserve = this.preserve.bind(this)
    document.addEventListener("turbo:before-morph-element", this.preserve)
    this.element.hidden = this.readValue || this.dismissed(this.keyValue)
  }

  disconnect() {
    document.removeEventListener("turbo:before-morph-element", this.preserve)
    clearTimeout(this.timer)
  }

  keyValueChanged() {
    clearTimeout(this.timer)
    if (this.timeValue > 0) {
      this.deadline = Date.now() + this.timeValue
      this.tick()
    }
  }

  tick() {
    const remaining = this.deadline - Date.now()
    if (remaining <= 0) return this.timeUp()

    if (this.hasTimerTarget) {
      this.timerTarget.textContent = this.timerTarget.dataset.template.replace("SECONDS", Math.ceil(remaining / 1000))
    }
    this.timer = setTimeout(() => this.tick(), Math.min(1000, remaining))
  }

  timeUp() {
    if (document.hidden) return this.keyValueChanged()
    if (!this.element.hidden) this.dismiss()
  }

  dismiss() {
    clearTimeout(this.timer)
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
