import { Controller } from "@hotwired/stimulus"
import { allowed, change, check, inApp, openSettings, startOn, turnOff, turnOn } from "turn_alerts"

export default class extends Controller {
  static targets = ["state"]
  static values = { wait: { type: Number, default: 1500 } }

  connect() {
    this.latest = 0
    this.refresh()
  }

  disconnect() {
    clearTimeout(this.watching)
  }

  async refresh() {
    const turn = this.latest += 1
    const turningOn = change()
    if (turningOn) this.show("busy")

    const state = await (turningOn || check())
    if (turn === this.latest) this.show(state)
  }

  cameBack() {
    if (inApp() && !document.hidden) this.refresh()
  }

  enable() {
    turnOn()
  }

  async disable() {
    const turn = this.latest += 1
    const state = await turnOff()
    if (turn === this.latest) this.show(state)
  }

  openSettings() {
    openSettings()
  }

  show(state) {
    this.stateTargets.forEach((element) => {
      element.hidden = element.dataset.state !== state
    })
    clearTimeout(this.watching)
    if (inApp() && [ "blocked", "denied" ].includes(state)) this.watch()
  }

  watch() {
    this.watching = setTimeout(() => this.lookAgain(), this.waitValue)
  }

  async lookAgain() {
    const turn = this.latest
    const unblocked = !document.hidden && await allowed().catch(() => false)
    if (turn !== this.latest || !this.element.isConnected) return
    if (!unblocked) return this.watch()

    await startOn()
    this.refresh()
  }
}
