import { Controller } from "@hotwired/stimulus"
import { refresh } from "refresh_queue"

const MINUTE = 60 * 1000
const LATE = 3000

export default class extends Controller {
  static values = { left: Number }

  disconnect() {
    clearInterval(this.timer)
  }

  leftValueChanged() {
    this.startsAt = Date.now() + this.leftValue
    this.asked = false
    clearInterval(this.timer)
    this.timer = setInterval(() => this.tick(), 250)
    this.tick()
  }

  tick() {
    const left = Math.max(0, this.startsAt - Date.now())
    const text = left > MINUTE ? `${Math.ceil(left / MINUTE)} min` : `${Math.ceil(left / 1000)} s`
    if (this.element.textContent !== text) this.element.textContent = text

    if (this.asked || Date.now() < this.startsAt + LATE) return
    this.asked = true
    refresh()
  }
}
