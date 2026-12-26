import { Controller } from "@hotwired/stimulus"
import { play } from "sounds"

const TAP_REACH = { mouse: 5, touch: 14, pen: 10 }
const RAISED = 0.45
const FLICK_REACH = 20
const FLICK_SPEED = 0.45
const FALLING_SPEED = 0.3
const SPEED_WINDOW = 80
const CLICK_WINDOW = 400
const MOST_TILT = 12

export default class extends Controller {
  static targets = ["flag"]
  static values = { refusal: String }

  connect() {
    this.listeners = new AbortController()
    const { signal } = this.listeners
    document.addEventListener("turbo:morph", () => this.restore(), { signal })
    window.addEventListener("pointermove", (event) => this.drag(event), { signal })
    window.addEventListener("pointerup", (event) => this.release(event), { signal })
    window.addEventListener("pointercancel", (event) => this.cancel(event), { signal })
  }

  disconnect() {
    this.listeners.abort()
    this.letGo()
  }

  grab(event) {
    if (this.held || !event.isPrimary || event.button !== 0 || event.ctrlKey) return

    const slot = event.currentTarget
    const hand = slot.parentElement
    this.gestureEndedAt = null
    this.held = {
      slot,
      value: slot.value,
      playable: slot.classList.contains("-playable"),
      pointer: event.pointerId,
      reach: TAP_REACH[event.pointerType] ?? TAP_REACH.touch,
      zoom: hand.getBoundingClientRect().width / hand.offsetWidth || 1,
      startX: event.clientX,
      startY: event.clientY,
      x: 0,
      y: 0,
      moved: false,
      trail: [event]
    }
    if (!this.held.playable) return

    slot.setPointerCapture(event.pointerId)
    this.showHeld()
  }

  drag(event) {
    const { held } = this
    if (event.pointerId !== held?.pointer) return
    if (event.type === "pointermove" && event.buttons === 0) return this.endGesture()

    held.x = (event.clientX - held.startX) / held.zoom
    held.y = (event.clientY - held.startY) / held.zoom
    held.trail.push(event)
    const justMoved = !held.moved && Math.hypot(held.x, held.y) > held.reach
    held.moved ||= justMoved

    if (held.playable) {
      if (justMoved) play("lift", { buzz: true })
      this.showHeld()
    } else if (justMoved) {
      this.endGesture()
      this.shake(held.slot)
    }
  }

  release(event) {
    if (event.pointerId !== this.held?.pointer) return

    this.drag(event)
    const { held } = this
    if (!held?.playable) {
      this.held = null
      return
    }

    const speed = this.speed(event.timeStamp)
    const flicked = -speed.y > FLICK_SPEED && -speed.y > Math.abs(speed.x) * 0.6 && -held.y > FLICK_REACH
    const played = !held.moved || flicked || (this.raised && speed.y < FALLING_SPEED)
    const from = held.slot.querySelector(".playing-card").getBoundingClientRect()

    this.endGesture()
    if (!played || !held.slot.isConnected) return

    held.slot.thrown = { from, speed: Math.hypot(speed.x, speed.y) }
    held.slot.form.requestSubmit(held.slot)
  }

  cancel(event) {
    if (event.pointerId === this.held?.pointer) this.endGesture()
  }

  click(event) {
    if (event.detail !== 0 && this.gestureEndedAt && performance.now() - this.gestureEndedAt < CLICK_WINDOW) event.preventDefault()
  }

  refuse(event) {
    this.click(event)
    if (!event.defaultPrevented) this.shake(event.currentTarget)
  }

  restore() {
    const { held } = this
    if (!held?.playable) return

    held.slot = this.element.querySelector(`.slot.-playable[value="${held.value}"]`)
    held.slot ? this.showHeld() : this.letGo()
  }

  showHeld() {
    const { slot, x, y, trail } = this.held
    const tilt = this.speed(trail.at(-1).timeStamp).x * 10
    slot.classList.add("-held")
    slot.style.setProperty("--drag-x", `${x}px`)
    slot.style.setProperty("--drag-y", `${y}px`)
    slot.style.setProperty("--drag-tilt", `${Math.max(-MOST_TILT, Math.min(MOST_TILT, tilt))}deg`)

    const ready = !this.held.moved || this.raised
    slot.classList.toggle("-ready", this.held.moved && ready)
    this.say(ready ? slot.dataset.handReleaseParam : null)
  }

  letGo() {
    const slot = this.held?.slot
    this.held = null
    this.say(null)
    if (!slot) return

    slot.classList.remove("-held", "-ready")
    const names = ["--drag-x", "--drag-y", "--drag-tilt"]
    names.forEach((name) => slot.style.removeProperty(name))
  }

  endGesture() {
    this.letGo()
    this.gestureEndedAt = performance.now()
  }

  say(text) {
    clearTimeout(this.refusalTimer)
    if (!this.hasFlagTarget) return

    const message = text || this.flagTarget.dataset.turn
    this.flagTarget.classList.toggle("-message", Boolean(text))
    if (this.flagTarget.textContent !== message) this.flagTarget.textContent = message
  }

  shake(slot) {
    play("refuse", { buzz: true })
    slot.classList.remove("-shake")
    void slot.offsetWidth
    slot.classList.add("-shake")
    slot.addEventListener("animationend", () => slot.classList.remove("-shake"), { once: true })

    if (this.refusalValue) {
      this.say(this.refusalValue)
      this.refusalTimer = setTimeout(() => this.say(null), 2200)
    }
  }

  speed(now) {
    const recent = this.held.trail = this.held.trail.filter((point) => now - point.timeStamp <= SPEED_WINDOW)
    if (recent.length < 2) return { x: 0, y: 0 }

    const first = recent[0]
    const last = recent.at(-1)
    const time = Math.max(now - first.timeStamp, 1)
    return { x: (last.clientX - first.clientX) / time, y: (last.clientY - first.clientY) / time }
  }

  get raised() {
    return -this.held.y > this.held.slot.offsetHeight * RAISED
  }
}
