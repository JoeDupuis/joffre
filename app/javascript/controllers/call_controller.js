import { Controller } from "@hotwired/stimulus"
import { join, state, stopWatching, supported, watch } from "call"

export default class extends Controller {
  static targets = ["box", "status", "join"]
  static values = { game: Number, url: String, user: Number, name: String, page: String }

  connect() {
    this.listeners = new AbortController()
    const { signal } = this.listeners
    document.addEventListener("call:change", () => this.show(), { signal })
    document.addEventListener("turbo:morph", () => this.show(), { signal })
    document.addEventListener("turbo:render", () => this.show(), { signal })
    if (supported) {
      this.table = { game: this.gameValue, url: this.urlValue, user: this.userValue, name: this.nameValue, page: this.pageValue, lobby: this.isLobby, over: this.isOver }
      this.room = watch(this.table)
    }
    this.show()
  }

  disconnect() {
    this.listeners.abort()
    if (supported) stopWatching(this.table)
  }

  joinTargetConnected() {
    if (this.listeners) this.show()
  }

  join() {
    join()
  }

  show() {
    const { inCall, joining, people } = state(this.room || null)
    const others = people.length > 0
    if (this.room) this.room.over = this.isOver
    this.element.classList.toggle("-in-call", inCall)
    this.boxTargets.forEach((box) => box.hidden = !supported || inCall)
    this.joinTargets.forEach((button) => {
      button.hidden = !supported || inCall
      button.disabled = joining
      const label = button.querySelector(".label")
      this.write(label, others ? label.dataset.join : label.dataset.start)
    })
    this.statusTargets.forEach((status) => {
      this.write(status, others ? status.dataset.names.replace("NAMES", () => this.list(people)) : status.dataset.nobody)
      status.hidden = !status.textContent
    })
    this.showSeats(people)
  }

  get isLobby() {
    return !this.element.matches(".table-app")
  }

  get isOver() {
    return Boolean(this.element.querySelector("#game-over"))
  }

  list(people) {
    return new Intl.ListFormat(document.documentElement.lang).format(new Set(people.map(({ name }) => name)))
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
