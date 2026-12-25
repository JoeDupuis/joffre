import { Controller } from "@hotwired/stimulus"
import { play } from "sounds"
import { presentsOn } from "gifts/drawing"
import { wrap } from "gifts/wrapping"
import HeroCard from "hero/card"
import { loadPicture, nextFrame, painted, random, wait } from "hero/motion"
import { finishIntro } from "hero/intro"
import { layersFor } from "hero/portraits"
import Shower from "hero/shower"

const DEALT = "joffre:dealt"
const TYPING_FOR = 2500
const DEAL_TIME = 1800
const PAPER_WAIT = 3000
const COAST = 9000

let wasSignedIn = null
let dealt = false

export default class extends Controller {
  static targets = ["wordmark", "fan", "slot", "canvas"]
  static values = { signedIn: Boolean, deck: Array, back: String, paper: String }

  async connect() {
    this.life = new AbortController()
    this.media = window.matchMedia("(prefers-reduced-motion: reduce)")
    this.cards = []
    this.awake = new Set()
    this.grabbed = null
    this.mouse = null
    this.coasting = false
    this.typing = false
    this.hiding = this.passwordFocused()
    this.shower = new Shower(this.canvasTarget, { faces: this.deckValue, back: this.backValue })

    const first = !this.alreadyDealt()
    const arrived = this.signedInValue && wasSignedIn === false
    wasSignedIn = this.signedInValue
    this.slotTargets.forEach((slot) => {
      slot.classList.remove("-alive")
      slot.querySelector(".mover")?.remove()
    })
    if (!first) {
      this.element.classList.add("-seen")
      this.reveal()
    }
    this.listen()

    const life = this.life
    const [built] = await Promise.all([this.build(life), first && !this.calm && presentsOn() && this.fetchPaper()])
    if (life.signal.aborted) return
    const shown = this.shownPlain()
    this.reveal()
    if (!built) return finishIntro(this.element)

    this.element.classList.add("-alive")
    let intro = null
    if (first && !shown && !this.calm) {
      this.shower.clear()
      const dealt = this.deal()
      const wrapped = presentsOn() ? this.cards.map((card) => wrap(card, dealt)) : []
      intro = Promise.all([dealt.then(() => wait(DEAL_TIME)), ...wrapped])
    }
    this.start()
    this.blinkers()
    this.cards.forEach((card) => card.pullHat(this.hiding))
    if (arrived) this.cheer()

    await intro
    if (life.signal.aborted) return
    await this.coast()
    await painted()
    if (!life.signal.aborted) finishIntro(this.element)
  }

  async coast() {
    if (this.calm || this.grabbed || !this.cards.every((card) => card.resting)) return

    this.coasting = true
    for (const card of this.cards) {
      await nextFrame()
      if (!this.coasting) return
      if (card.resting) card.coast(performance.now(), COAST)
    }
  }

  takeOver() {
    this.coasting = false
    this.cards.forEach((card) => card.takeOver())
  }

  disconnect() {
    this.takeOver()
    this.life.abort()
    cancelAnimationFrame(this.frame)
    clearTimeout(this.typingTimer)
    this.shower.empty()
  }

  get calm() {
    return this.media.matches
  }

  async build(life) {
    try {
      const cards = this.slotTargets.map((slot, i) => new HeroCard(slot, i, this))
      await Promise.all(cards.map(async (card) => {
        await card.build(await layersFor(card.slot.dataset.portrait, card.slot.querySelector(".face").src))
      }))
      if (life.signal.aborted) return false

      this.cards = cards
      cards.forEach((card) => card.show())
      return true
    } catch {
      return false
    }
  }

  fetchPaper() {
    return Promise.race([loadPicture(this.paperValue).catch(() => {}), wait(PAPER_WAIT)])
  }

  reveal() {
    this.element.classList.add("-dealt")
  }

  alreadyDealt() {
    try {
      if (sessionStorage.getItem(DEALT)) dealt = true
      sessionStorage.setItem(DEALT, "yes")
    } catch {}
    const before = dealt
    dealt = true
    return before
  }

  shownPlain() {
    return getComputedStyle(this.fanTarget).visibility === "visible"
  }

  async deal() {
    const middle = (this.cards[1].centerX + this.cards[2].centerX) / 2
    this.cards.forEach((card) => card.waitAt({ x: middle, y: -220 }))
    await painted()
    this.cards.forEach((card, i) => card.deal(160 + i * 130))
  }

  listen() {
    const on = (target, type, handler) => target.addEventListener(type, handler, { signal: this.life.signal, passive: true })
    const measure = () => this.cards.forEach((card) => card.measure())

    on(window, "resize", measure)
    on(window, "scroll", measure)
    on(window, "pointermove", (event) => {
      if (event.pointerType !== "mouse") return

      this.takeOver()
      this.mouse = { x: event.clientX, y: event.clientY }
    })
    this.fanTarget.addEventListener("pointerdown", () => this.takeOver(), { signal: this.life.signal, passive: true, capture: true })
    on(document.documentElement, "mouseleave", () => this.mouse = null)
    on(document, "input", () => this.type())
    on(document, "focusin", () => this.hide(this.passwordFocused()))
    on(document, "focusout", () => this.hide(false))
    on(this.fanTarget, "pointerover", () => this.prepare())
    on(this.media, "change", () => this.calmDown())
  }

  prepare() {
    if (!this.calm) this.shower.prepare().catch(() => {})
  }

  type() {
    this.takeOver()
    this.typing = true
    clearTimeout(this.typingTimer)
    this.typingTimer = setTimeout(() => this.typing = false, TYPING_FOR)
  }

  passwordFocused() {
    return Boolean(document.activeElement?.matches("input[type=password]"))
  }

  hide(hiding) {
    if (hiding === this.hiding) return

    this.hiding = hiding
    if (hiding) play("lift")
    this.cards.forEach((card, i) => setTimeout(() => {
      if (this.hiding === hiding) card.pullHat(hiding)
    }, hiding && !this.calm ? i * 70 : 0))
  }

  start() {
    let before = performance.now()
    const tick = (now) => {
      const dt = Math.max(0, Math.min(0.034, (now - before) / 1000))
      before = now
      this.move(dt, now)
      this.shower.step(dt)
      this.frame = requestAnimationFrame(tick)
    }
    cancelAnimationFrame(this.frame)
    this.frame = requestAnimationFrame(tick)
  }

  move(dt, now) {
    if (this.calm) return
    if (this.element.getBoundingClientRect().bottom < 0 && this.cards.every((card) => card.mode === "home" && !card.landing)) return

    this.cards.forEach((card) => {
      if (now < card.coastsUntil) return

      card.takeOver()
      card.step(dt / 2, now)
      card.step(dt / 2, now)
      card.draw()
    })
  }

  calmDown() {
    if (!this.calm) return

    this.takeOver()
    this.grabbed = null
    this.shower.empty()
    this.cards.forEach((card) => {
      card.rest()
      card.draw()
      card.lower()
    })
  }

  blinkers() {
    const { signal } = this.life
    this.cards.forEach(async (card) => {
      while (!signal.aborted) {
        await wait(random(2200, 5600))
        if (!signal.aborted && !this.calm && !this.typing && !document.hidden) await card.blink()
      }
    })
  }

  async performed(card) {
    if (this.calm) return

    this.awake.add(card.suit)
    if (this.awake.size < this.cards.length) return

    this.awake.clear()
    await wait(150)
    this.cheer()
    this.spill()
  }

  cheer() {
    if (this.calm || this.life.signal.aborted) return

    this.takeOver()
    play("win")
    this.cards.forEach((card) => card.tossHat())
  }

  swing() {
    if (this.calm || !this.cards.length) return

    this.takeOver()
    this.wordmarkTarget.animate([0, 9, -6, 4, -2, 0].map((turn) => ({ rotate: `${turn}deg` })), { duration: 1300, easing: "ease-in-out" })
    this.cards.forEach((card) => {
      card.vy -= random(160, 340)
      card.vr += random(-60, 60)
    })
    this.spill()
  }

  async spill() {
    const { signal } = this.life
    await this.shower.prepare().catch(() => {})
    if (signal.aborted || !this.shower.faces) return

    const cardWidth = this.slotTargets[0].offsetWidth
    play("shuffle")
    this.shower.spill({
      from: this.wordmarkTarget.getBoundingClientRect(),
      floor: this.element.getBoundingClientRect().bottom - cardWidth * 0.62 - 8,
      width: Math.max(58, Math.min(110, cardWidth * 0.72))
    })
  }

  keep(event) {
    if (event.target !== this.fanTarget) return

    event.preventDefault()
    const faces = event.detail.newElement?.querySelectorAll(".face") || []
    const current = this.slotTargets.map((slot) => slot.querySelector(".playing-card > .face"))
    if (faces.length !== current.length || current.every((image, i) => image.src === faces[i].src)) return

    current.forEach((image, i) => {
      image.src = faces[i].src
      this.slotTargets[i].dataset.portrait = faces[i].closest(".slot").dataset.portrait
    })
    this.disconnect()
    this.connect()
  }

  keepClass(event) {
    if (event.target === this.element && event.detail.attributeName === "class") event.preventDefault()
  }
}
