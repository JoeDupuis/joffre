import { Controller } from "@hotwired/stimulus"
import { play } from "sounds"

export default class extends Controller {
  static targets = ["flag"]
  static values = { refusal: String }

  restore = () => {
    const slot = this.lifted && this.element.querySelector(`.slot.-playable[value="${this.lifted}"]`)
    if (slot) this.lift(slot)
  }

  connect() {
    document.addEventListener("turbo:morph", this.restore)
  }

  disconnect() {
    document.removeEventListener("turbo:morph", this.restore)
  }

  pick(event) {
    const slot = event.currentTarget
    if (event.detail === 0 || !this.touched(event) || slot.value === this.lifted) {
      this.lifted = null
      return
    }

    event.preventDefault()
    this.lower()
    this.lift(slot)
    play("lift", { buzz: true })
  }

  lift(slot) {
    this.lifted = slot.value
    slot.classList.add("-lifted")
    if (this.hasFlagTarget) this.flagTarget.textContent = slot.dataset.handPromptParam
  }

  lower() {
    this.lifted = null
    this.element.querySelectorAll(".-lifted").forEach((slot) => slot.classList.remove("-lifted"))
  }

  touched(event) {
    return event.pointerType ? event.pointerType !== "mouse" : window.matchMedia("(hover: none)").matches
  }

  refuse(event) {
    const slot = event.currentTarget
    this.lower()
    play("refuse", { buzz: true })
    slot.classList.remove("-shake")
    void slot.offsetWidth
    slot.classList.add("-shake")
    slot.addEventListener("animationend", () => slot.classList.remove("-shake"), { once: true })

    if (this.hasFlagTarget && this.refusalValue) this.flagTarget.textContent = this.refusalValue
  }
}
