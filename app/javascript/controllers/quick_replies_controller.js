import { Controller } from "@hotwired/stimulus"

const HOLD_TIME = 350
const HOVER_TIME = 120
const LEAVE_TIME = 300
const SLOW_AFTER = 20000
const BURST = 3
const BURST_TIME = 10000
const REST_TIME = 5000
const GAP = 10
const EDGE = 4
const TIP_KEY = "joffre:quick-replies-tip"
const TIPS = 3
const TIP_EVERY = 2000
const TIP_TIME = 6000

export default class extends Controller {
  static targets = ["opener", "table", "tip"]

  connect() {
    this.sentAt = []
    this.releasedAt = 0
    this.readWait()
    this.tipTimer = setTimeout(() => this.offerTip(), TIP_EVERY)
  }

  disconnect() {
    clearTimeout(this.tipTimer)
    this.cancel()
  }

  leavePage() {
    this.hideTip()
    this.cancel()
  }

  readWait() {
    const waited = this.hasTableTarget ? this.tableTarget.dataset.waited : ""
    if (waited === this.waited) return

    this.waited = waited
    this.waitingSince = waited ? Date.now() - Number(waited) : null
  }

  hover(event) {
    if (event.pointerType !== "mouse") return

    clearTimeout(this.leaving)
    if (this.menu) return
    const opener = event.currentTarget
    this.waiting = setTimeout(() => this.open(opener), HOVER_TIME)
  }

  leave(event) {
    if (event.pointerType !== "mouse") return

    clearTimeout(this.waiting)
    this.closeSoon()
  }

  closeSoon() {
    clearTimeout(this.leaving)
    this.leaving = setTimeout(() => this.close(), LEAVE_TIME)
  }

  press(event) {
    this.held = false
    if (event.pointerType === "mouse" || !event.isPrimary) return

    const opener = event.currentTarget
    clearTimeout(this.waiting)
    this.waiting = setTimeout(() => {
      if (!this.open(opener, true)) return
      this.held = true
      this.learned()
      navigator.vibrate?.(12)
    }, HOLD_TIME)
  }

  slide(event) {
    if (!this.held || event.pointerType === "mouse") return

    const button = this.buttonAt(event)
    if (button === this.pointed) return

    this.pointed?.classList.remove("-pointed")
    button?.classList.add("-pointed")
    this.pointed = button
  }

  release(event) {
    if (event.pointerType === "mouse") return

    clearTimeout(this.waiting)
    this.releasedAt = Date.now()
    const button = this.held && this.buttonAt(event)
    this.pointed = null
    if (button) button.form.requestSubmit(button)
  }

  cancel() {
    clearTimeout(this.waiting)
    clearTimeout(this.leaving)
    this.held = false
    this.pointed = null
    this.close()
  }

  keep(event) {
    event.preventDefault()
  }

  click(event) {
    if (this.held && event.detail > 0) {
      this.held = false
      event.stopImmediatePropagation()
      return
    }

    this.cancel()
  }

  sent() {
    if (!this.menu) return

    this.sentAt = [ ...this.sentAt, Date.now() ].slice(-BURST)
    this.close()
  }

  buttonAt({ clientX, clientY }) {
    const button = document.elementFromPoint(clientX, clientY)?.closest(".quick-replies button")
    return button?.disabled ? null : button
  }

  open(opener, held = false) {
    const options = this.optionsFor(opener)
    if (!options || !opener.offsetParent || this.chatOpen) return false

    this.close()
    this.hideTip()
    this.menu = document.createElement("div")
    this.menu.className = "quick-replies"
    const form = options.cloneNode(true)
    form.hidden = false
    this.menu.append(form)
    this.menu.addEventListener("pointerenter", () => clearTimeout(this.leaving))
    this.menu.addEventListener("pointerleave", (event) => event.pointerType === "mouse" && this.closeSoon())

    if (held) {
      this.shade = document.createElement("div")
      this.shade.className = "quick-replies-shade"
      this.shade.addEventListener("click", () => Date.now() - this.releasedAt > LEAVE_TIME && this.close())
      this.stage.append(this.shade)
    }
    this.stage.append(this.menu)
    this.place(opener)
    this.rest()
    return true
  }

  close() {
    clearTimeout(this.resting)
    this.menu?.remove()
    this.shade?.remove()
    this.menu = this.shade = null
  }

  optionsFor(opener) {
    const overlay = opener.closest(".overlay")
    if (overlay) return overlay.querySelector(".reply-options")
    if (!this.hasTableTarget) return null

    const slow = this.waitingSince && Date.now() - this.waitingSince > SLOW_AFTER
    return (slow && this.tableTarget.querySelector("[data-moment=slow]")) || this.tableTarget.querySelector(".reply-options")
  }

  place(opener) {
    const frame = this.stage.getBoundingClientRect()
    const zoom = frame.width / this.stage.offsetWidth
    const button = opener.getBoundingClientRect()
    const top = (button.top - frame.top) / zoom
    const bottom = (button.bottom - frame.top) / zoom
    const down = Boolean(opener.closest(".overlay"))
    const room = down ? this.stage.offsetHeight - bottom : top
    this.menu.classList.toggle("-low", this.menu.offsetHeight + GAP + EDGE > room)
    const height = this.menu.offsetHeight
    const wanted = down ? bottom + GAP : top - GAP - height
    this.menu.style.top = `${Math.max(EDGE, Math.min(this.stage.offsetHeight - height - EDGE, wanted))}px`
    this.menu.style.right = `${Math.max(EDGE, (frame.right - button.right) / zoom)}px`
  }

  rest() {
    const [ first ] = this.sentAt
    const last = this.sentAt.at(-1)
    const left = this.sentAt.length === BURST && last - first < BURST_TIME ? last + REST_TIME - Date.now() : 0
    this.menu.querySelectorAll("button").forEach((button) => button.disabled = left > 0)
    if (left > 0) this.resting = setTimeout(() => this.rest(), left)
  }

  offerTip() {
    if (this.tipsLeft <= 0 || !this.hasTipTarget || !window.matchMedia("(hover: none)").matches) return

    const opener = this.openerTargets.find((button) => !button.closest(".overlay"))
    const busy = !opener?.offsetParent || this.chatOpen || this.menu || !this.hasTableTarget || this.stage.querySelector(".overlay:not([hidden])")
    if (busy) {
      this.tipTimer = setTimeout(() => this.offerTip(), TIP_EVERY)
      return
    }

    this.tipTarget.hidden = false
    this.tipsLeft -= 1
    this.tipTimer = setTimeout(() => this.hideTip(), TIP_TIME)
  }

  hideTip() {
    if (!this.hasTipTarget || this.tipTarget.hidden) return

    clearTimeout(this.tipTimer)
    this.tipTarget.hidden = true
  }

  learned() {
    this.tipsLeft = 0
    clearTimeout(this.tipTimer)
  }

  get tipsLeft() {
    try {
      return Number(localStorage.getItem(TIP_KEY) ?? TIPS)
    } catch {
      return 0
    }
  }

  set tipsLeft(count) {
    try {
      localStorage.setItem(TIP_KEY, count)
    } catch {}
  }

  get stage() {
    return this.element.querySelector(".stage")
  }

  get chatOpen() {
    return Boolean(this.element.querySelector(".chat:not([hidden])"))
  }
}
