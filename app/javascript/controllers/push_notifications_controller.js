import { Controller } from "@hotwired/stimulus"
import { change, check, inApp, openSettings, turnOff, turnOn } from "turn_alerts"

export default class extends Controller {
  static targets = ["state"]

  connect() {
    this.latest = 0
    this.refresh()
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
  }
}
