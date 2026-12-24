import { Controller } from "@hotwired/stimulus"
import { elsewhere, leave, state, toggleMute } from "call"

export default class extends Controller {
  static targets = ["back", "name", "status", "mute"]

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

  mute() {
    toggleMute()
  }

  leave() {
    leave()
  }

  show() {
    const table = elsewhere()
    this.element.hidden = !table
    if (!table) return

    const { muted, people } = state()
    this.backTarget.href = table.page
    this.write(this.nameTarget, table.name)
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
