import { Controller } from "@hotwired/stimulus"
import { leave, state, stay } from "call"
import { play } from "sounds"

export default class extends Controller {
  static targets = ["reason", "stay"]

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

  stay() {
    stay()
  }

  leave() {
    leave()
  }

  show() {
    const { question } = state()
    if (question) this.reasonTargets.forEach((reason) => reason.hidden = reason.dataset.reason !== question)
    if (this.element.hidden === !question) return

    this.element.hidden = !question
    if (!question) return this.before?.focus?.({ preventScroll: true })

    this.before = document.activeElement
    this.stayTarget.focus({ preventScroll: true })
    play("message")
  }
}
