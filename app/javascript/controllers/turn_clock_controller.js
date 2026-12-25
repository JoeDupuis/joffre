import { Controller } from "@hotwired/stimulus"

const SHOWN_UNDER = { quick: 60 * 1000, relaxed: 60 * 1000, slow: 6 * 60 * 60 * 1000 }
const MINUTE = 60 * 1000
const HOUR = 60 * MINUTE
const WARNING = 10

export default class extends Controller {
  static targets = ["face", "voice"]
  static values = { left: { type: Number, default: -1 }, limit: String, warning: String }

  disconnect() {
    clearInterval(this.timer)
  }

  leftValueChanged() {
    this.run(this.leftValue < 0 ? null : Date.now() + this.leftValue)
  }

  faceTargetConnected() {
    this.tick()
  }

  set({ detail: { deadline } }) {
    this.leftValue = deadline === null ? -1 : Math.max(0, deadline - Date.now())
    this.run(deadline)
  }

  run(deadline) {
    if (deadline === null || deadline > Date.now() + WARNING * 1000) this.warned = false
    this.deadline = deadline
    clearInterval(this.timer)
    if (deadline !== null) this.timer = setInterval(() => this.tick(), 250)
    this.tick()
  }

  tick() {
    const left = this.deadline == null ? Infinity : Math.max(0, this.deadline - Date.now())
    const limit = SHOWN_UNDER[this.limitValue]
    const showing = left <= limit
    this.element.classList.toggle("-running-out", showing && this.limitValue !== "slow")
    if (showing) this.element.style.setProperty("--time-left", (left / limit).toFixed(3))

    this.faceTargets.forEach((face) => {
      const text = showing ? this.write(left) : ""
      if (face.textContent !== text) face.textContent = text
      face.hidden = !showing
    })
    this.warn(left)
  }

  warn(left) {
    if (this.warned || left > WARNING * 1000 || left === 0 || !this.hasFaceTarget) return

    this.warned = true
    this.voiceTarget.textContent = this.warningValue
  }

  write(left) {
    if (left < MINUTE) return `${Math.ceil(left / 1000)} s`
    if (left < HOUR) return `${Math.ceil(left / MINUTE)} min`

    return `${Math.floor(left / HOUR)} h`
  }
}
