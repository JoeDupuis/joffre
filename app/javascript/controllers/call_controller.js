import { Controller } from "@hotwired/stimulus"
import { join, leave, state, stopWatching, supported, toggleMute, watch } from "call"

export default class extends Controller {
  static targets = ["box", "status", "join", "leave", "problem", "mute"]
  static values = { game: Number, url: String, user: Number, name: String, page: String, muted: String, open: String }

  connect() {
    this.listeners = new AbortController()
    const { signal } = this.listeners
    document.addEventListener("call:change", () => this.show(), { signal })
    document.addEventListener("turbo:morph", () => this.show(), { signal })
    document.addEventListener("turbo:render", () => this.show(), { signal })
    if (supported) {
      this.table = { game: this.gameValue, url: this.urlValue, user: this.userValue, name: this.nameValue, page: this.pageValue }
      this.room = watch(this.table)
    }
    this.show()
  }

  disconnect() {
    this.listeners.abort()
    if (supported) stopWatching(this.table)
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

    const { inCall, joining, muted, problem, people } = state(this.room || null)
    this.element.classList.toggle("-in-call", inCall)
    this.element.classList.toggle("-call-on", !inCall && people.length > 0)
    this.boxTargets.forEach((box) => box.hidden = !supported)
    this.joinTargets.forEach((button) => {
      button.hidden = inCall
      button.disabled = joining
    })
    this.leaveTargets.forEach((button) => button.hidden = !inCall)
    this.statusTargets.forEach((status) => this.write(status, this.status(status, inCall, people)))
    this.problemTargets.forEach((element) => {
      this.write(element, problem ? element.dataset[problem] : "")
      element.hidden = !problem
    })

    this.muteTargets.forEach((button) => {
      button.hidden = !inCall
      button.classList.toggle("-off", muted)
      button.ariaPressed = String(muted)
      this.write(button.querySelector(".label"), muted ? this.mutedValue : this.openValue)
    })
    this.showSeats(people)
  }

  status(element, inCall, people) {
    const { nobody, alone, names } = element.dataset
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
