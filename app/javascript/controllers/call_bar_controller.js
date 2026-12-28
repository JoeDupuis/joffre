import { Controller } from "@hotwired/stimulus"
import { bar, dismiss, hush, join, leave, state, toggleMute } from "call"

export default class extends Controller {
  static targets = ["back", "name", "status", "mute", "leave", "join", "close", "spoken"]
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

  join() {
    join()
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
    const shown = bar()
    this.element.hidden = !shown
    this.write(this.spokenTarget, shown?.problem ? this.statusTarget.dataset[shown.problem] : "")
    if (!shown) return

    const { room, away, inCall, problem } = shown
    const { muted, joining, people } = state(room)
    this.muteTarget.hidden = !inCall
    this.leaveTarget.hidden = !inCall
    this.joinTarget.hidden = Boolean(inCall) || Boolean(problem)
    this.joinTarget.disabled = joining
    this.closeTarget.hidden = Boolean(inCall) && !problem
    this.element.classList.toggle("-problem", Boolean(problem))
    this.element.classList.toggle("-live", Boolean(inCall))
    this.element.classList.toggle("-ended", [ "nobody", "unanswered" ].includes(problem))
    if (away) this.backTarget.href = room.page
    else this.backTarget.removeAttribute("href")
    this.describe(room, away, inCall, problem, people)
    this.muteTarget.classList.toggle("-off", muted)
    this.muteTarget.ariaPressed = String(muted)
    this.write(this.muteTarget.querySelector(".label"), muted ? this.muteTarget.dataset.muted : this.muteTarget.dataset.open)
  }

  describe(room, away, inCall, problem, people) {
    const { title, alone, names, connected, talking } = this.statusTarget.dataset
    const list = new Intl.ListFormat(document.documentElement.lang).format(new Set(people.map(({ name }) => name)))
    const named = !problem && !away && people.length > 0
    this.element.classList.toggle("-with", named && Boolean(inCall))
    this.write(this.nameTarget, named ? list : away ? room.name : title)
    this.write(this.statusTarget, problem ? this.statusTarget.dataset[problem] : named ? (inCall ? connected : talking) : people.length === 0 ? alone : names.replace("NAMES", () => list))
  }

  write(element, text) {
    if (element.textContent !== text) element.textContent = text
  }
}
