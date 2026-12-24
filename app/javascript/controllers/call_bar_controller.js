import { Controller } from "@hotwired/stimulus"
import { dismiss, elsewhere, hush, leave, state, toggleMute } from "call"

export default class extends Controller {
  static targets = ["back", "name", "status", "mute", "leave", "close"]
  static values = { silenced: Array }

  connect() {
    this.listeners = new AbortController()
    const { signal } = this.listeners
    document.addEventListener("call:change", () => this.show(), { signal })
    document.addEventListener("turbo:morph", () => this.show(), { signal })
    this.show()
  }

  disconnect() {
    this.listeners.abort()
  }

  silencedValueChanged(users) {
    hush(users)
  }

  mute() {
    toggleMute()
  }

  leave() {
    leave()
  }

  close() {
    dismiss()
  }

  show() {
    const table = elsewhere()
    this.element.hidden = !table
    if (!table) return

    this.backTarget.href = table.page
    this.write(this.nameTarget, table.name)
    this.muteTarget.hidden = this.leaveTarget.hidden = Boolean(table.problem)
    this.closeTarget.hidden = !table.problem
    this.element.classList.toggle("-problem", Boolean(table.problem))
    if (table.problem) return this.write(this.statusTarget, this.statusTarget.dataset[table.problem])

    const { muted, people } = state()
    this.write(this.statusTarget, this.status(people))
    this.muteTarget.classList.toggle("-off", muted)
    this.muteTarget.ariaPressed = String(muted)
    this.write(this.muteTarget.querySelector(".label"), muted ? this.muteTarget.dataset.muted : this.muteTarget.dataset.open)
  }

  status(people) {
    const { alone, names } = this.statusTarget.dataset
    if (people.length === 0) return alone

    const list = new Intl.ListFormat(document.documentElement.lang).format(new Set(people.map(({ name }) => name)))
    return names.replace("NAMES", () => list)
  }

  write(element, text) {
    if (element.textContent !== text) element.textContent = text
  }
}
