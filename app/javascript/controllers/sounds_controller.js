import { Controller } from "@hotwired/stimulus"
import { play, soundsOn, turnSounds } from "sounds"

export default class extends Controller {
  static targets = ["choice"]

  connect() {
    this.show = this.show.bind(this)
    document.addEventListener("turbo:morph", this.show)
    this.show()
  }

  disconnect() {
    document.removeEventListener("turbo:morph", this.show)
  }

  choose({ params }) {
    const wasOn = soundsOn()
    turnSounds(params.on)
    if (params.on && !wasOn) play("button", { buzz: true })
    this.show()
  }

  show() {
    this.choiceTargets.forEach((choice) => {
      const chosen = (choice.dataset.soundsOnParam === "true") === soundsOn()
      choice.classList.toggle("-on", chosen)
      choice.setAttribute("aria-pressed", chosen)
    })
  }
}
