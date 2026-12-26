import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["points", "trick", "start", "sum"]

  play({ currentTarget, params: { legal } }) {
    const trick = currentTarget.closest(".lesson-trick")
    const question = trick.querySelector(".question")
    if (!legal) {
      question.hidden = true
      trick.querySelector(".explain").hidden = false
      this.reveal(trick)
      if (!this.calm) {
        currentTarget.animate([0, -5, 5, -3, 0].map((x) => ({ translate: `${x}px` })), { duration: 280 })
      }
      return
    }

    const origin = currentTarget.getBoundingClientRect()
    trick.querySelector(".choice").hidden = true
    trick.querySelector(".answer").hidden = false
    trick.querySelectorAll(".frame > .lesson-card").forEach((card) => card.hidden = false)
    trick.classList.add("-played")
    this.score(trick === this.trickTarget ? 9 : 7)
    this.moveCard(trick, origin)
    trick.querySelector(".answer h3").focus({ preventScroll: true })
    this.reveal(trick)
  }

  continue() {
    this.show(this.trickTargets[1], 9)
  }

  restart() {
    this.show(this.trickTarget, 3)
  }

  show(trick, score) {
    for (const turn of this.trickTargets) turn.hidden = turn !== trick
    trick.classList.remove("-played")
    trick.querySelector(".choice").hidden = false
    trick.querySelector(".answer").hidden = true
    trick.querySelector(".question").hidden = false
    trick.querySelectorAll(".explain, .-yours .lesson-card, .-next .lesson-card").forEach((element) => element.hidden = true)
    this.score(score)
    trick.querySelector("button").focus({ preventScroll: true })
    this.reveal(trick)
  }

  reveal(trick) {
    trick.scrollIntoView({ block: "nearest", behavior: this.calm ? "instant" : "smooth" })
  }

  score(points) {
    this.pointsTarget.textContent = points
    this.startTarget.hidden = points !== 3
    this.sumTarget.hidden = points === 3
    this.sumTarget.textContent = points === 9 ? "3 + 1 + 5 = 9" : "9 + 1 − 3 = 7"
  }

  moveCard(trick, origin) {
    if (this.calm) return
    const card = trick.querySelector(".-yours .lesson-card")
    const end = card.getBoundingClientRect()
    card.animate([
      { transformOrigin: "top left", transform: `translate(${origin.left - end.left}px, ${origin.top - end.top}px) scale(${origin.width / end.width})` },
      { transformOrigin: "top left", transform: "none" }
    ], { duration: 340, easing: "cubic-bezier(.2, .8, .25, 1)" })
    trick.querySelector(".-next .lesson-card")?.animate([
      { opacity: 0, transform: "translateY(-12px)" },
      { opacity: 1, transform: "none" }
    ], { duration: 200, delay: 300, fill: "backwards" })
  }

  get calm() {
    return matchMedia("(prefers-reduced-motion: reduce)").matches
  }
}
