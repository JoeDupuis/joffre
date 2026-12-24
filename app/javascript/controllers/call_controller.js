import { Controller } from "@hotwired/stimulus"
import { join, leave, state, stopWatching, supported, toggleMute, watch } from "call"

export default class extends Controller {
  static targets = ["box", "status", "join", "leave", "problem", "mute"]
  static values = { game: Number, url: String, user: Number, muted: String, open: String }

  connect() {
    this.listeners = new AbortController()
    const { signal } = this.listeners
    document.addEventListener("call:change", () => this.show(), { signal })
    document.addEventListener("turbo:morph", () => this.show(), { signal })
    document.addEventListener("turbo:render", () => this.show(), { signal })
    if (supported) watch(this.gameValue, this.urlValue, this.userValue)
    this.show()
  }

  disconnect() {
    this.listeners.abort()
    if (supported) stopWatching(this.gameValue)
  }

  boxTargetConnected() {
    if (this.listeners) this.show()
  }

  join() {
    join()
  }

  leave() {
    leave()
  }

  mute() {
    toggleMute()
  }

  show() {
    if (!this.hasBoxTarget) return

    const { inCall, joining, muted, problem, people } = state()
    this.element.classList.toggle("-in-call", inCall)
    this.element.classList.toggle("-call-on", !inCall && people.length > 0)
    this.boxTarget.hidden = !supported
    this.joinTarget.hidden = inCall
    this.joinTarget.disabled = joining
    this.leaveTarget.hidden = !inCall
    this.write(this.statusTarget, this.status(inCall, people))
    this.write(this.problemTarget, problem ? this.problemTarget.dataset[problem] : "")
    this.problemTarget.hidden = !problem

    this.muteTargets.forEach((button) => {
      button.hidden = !inCall
      button.classList.toggle("-off", muted)
      button.ariaPressed = String(muted)
      this.write(button.querySelector(".label"), muted ? this.mutedValue : this.openValue)
    })
    this.showSeats(people)
  }

  status(inCall, people) {
    const { nobody, alone, names } = this.statusTarget.dataset
    if (people.length === 0) return inCall ? alone : nobody

    const list = new Intl.ListFormat(document.documentElement.lang).format(new Set(people.map(({ name }) => name)))
    return names.replace("NAMES", () => list)
  }

  showSeats(people) {
    this.element.querySelectorAll(".seat[data-player]").forEach((seat) => {
      const person = people.find(({ player }) => String(player) === seat.dataset.player)
      const call = person && (person.muted ? "off" : person.talking ? "talking" : "on")
      if (call === seat.dataset.call) return

      if (call) seat.dataset.call = call
      else delete seat.dataset.call
    })
  }

  write(element, text) {
    if (element.textContent !== text) element.textContent = text
  }
}
