import { Controller } from "@hotwired/stimulus"
import { Turbo } from "@hotwired/turbo-rails"

const PARTS = ["table-topbar", "table-felt", "table-panel", "table-results", "table-menu"]
const AWAY_AFTER = 5000
const AWAKE_FOR = 3 * 60 * 1000
const OPENING_HOLD = 900
const REQUEST_TIMEOUT = 15000
const LONGEST_RETRY = 15000

export default class extends Controller {
  static targets = ["bar", "caption", "announcer", "offline"]
  static values = {
    movesUrl: String,
    sightingUrl: String,
    pace: Number,
    release: String,
    game: Number,
    move: Number,
    hold: Number,
    behind: Boolean,
    faces: Array
  }

  connect() {
    this.epoch = 0
    this.queue = []
    this.reported = 0
    this.sending = false
    this.hiddenAt = document.hidden ? Date.now() : null

    this.listeners = new AbortController()
    const { signal } = this.listeners
    document.addEventListener("turbo:before-stream-render", (event) => this.streamed(event), { signal })
    document.addEventListener("turbo:render", () => this.adopt(), { signal })
    document.addEventListener("visibilitychange", () => this.visibilityChanged(), { signal })
    window.addEventListener("pageshow", (event) => event.persisted && this.sync(), { signal })
    window.addEventListener("online", () => this.sync(), { signal })

    const stream = document.getElementById("game-stream")
    this.connectionLost = !stream?.hasAttribute("connected")
    this.observer = new MutationObserver(() => this.connectionChanged(stream))
    if (stream) this.observer.observe(stream, { attributes: true, attributeFilter: ["connected"] })

    this.loadFaces()
    this.adopt()
  }

  disconnect() {
    this.epoch++
    this.listeners.abort()
    this.observer.disconnect()
    clearTimeout(this.timer)
    clearTimeout(this.retryTimer)
    clearTimeout(this.sleepTimer)
    this.letSleep()
  }

  adopt() {
    this.epoch++
    this.queue = []
    this.shown = this.moveValue
    this.shownAt = Date.now()
    this.hold = Math.min(this.holdValue, OPENING_HOLD)
    this.returning = this.behindValue
    this.current = !this.behindValue
    this.stayAwake()
    if (this.current) this.settle()
    this.sync()
  }

  loadFaces() {
    this.faces = this.facesValue.map((url) => {
      const image = new Image()
      image.src = url
      return image
    })
  }

  streamed(event) {
    if (event.target.getAttribute("action") !== "refresh") return

    event.preventDefault()
    this.sync()
  }

  connectionChanged(stream) {
    if (!stream.hasAttribute("connected")) {
      this.connectionLost = true
    } else if (this.connectionLost) {
      this.connectionLost = false
      this.sync()
    }
  }

  visibilityChanged() {
    if (document.hidden) {
      this.hiddenAt = Date.now()
      clearTimeout(this.timer)
      return
    }

    if (this.hiddenAt && Date.now() - this.hiddenAt > AWAY_AFTER) this.returning = true
    this.hiddenAt = null
    this.shownAt = Date.now()
    this.hold = Math.min(this.hold, OPENING_HOLD)
    this.stayAwake()
    this.sync()
  }

  async sync(params = { after: this.shown }) {
    if (document.hidden || this.sending) return
    if (this.fetching === this.epoch) {
      this.stale = true
      return
    }

    clearTimeout(this.retryTimer)
    const epoch = this.epoch
    this.fetching = epoch
    this.stale = false

    try {
      const response = await fetch(`${this.movesUrlValue}?${new URLSearchParams(params)}`, { headers: { Accept: "text/html" }, cache: "no-store", signal: AbortSignal.timeout(REQUEST_TIMEOUT) })
      if (epoch !== this.epoch) return
      if (response.redirected || response.status === 404) return this.leave()
      if (!response.ok) throw new Error(`Moves request failed with ${response.status}`)

      const page = document.createElement("template")
      page.innerHTML = await response.text()
      if (epoch !== this.epoch) return

      this.retryDelay = null
      this.queue = Array.from(page.content.children).filter((element) => element instanceof HTMLTemplateElement)
      this.advance()
    } catch {
      if (epoch === this.epoch) this.retry(params)
    } finally {
      if (epoch === this.epoch) {
        this.fetching = null
        if (this.stale) this.sync()
      }
    }
  }

  retry(params) {
    this.retryDelay = Math.min((this.retryDelay || 1000) * 2, LONGEST_RETRY)
    this.retryTimer = setTimeout(() => this.sync(params.again ? undefined : { after: this.shown }), this.retryDelay)
  }

  leave() {
    Turbo.visit(window.location.href, { action: "replace" })
  }

  advance() {
    clearTimeout(this.timer)
    const next = this.queue[0]
    if (!next || document.hidden) return

    const repeats = Number(next.dataset.move) === this.shown
    const wait = repeats ? 0 : this.shownAt + this.hold * this.paceValue - Date.now()
    if (this.returning && this.queue.length > 1) this.showBar()

    if (wait > 0) {
      this.timer = setTimeout(() => this.advance(), wait)
      return
    }

    this.queue.shift()
    this.show(next)
    if (this.queue.length > 0) this.advance()
  }

  show(template) {
    const { move, hold, caption, past, release } = template.dataset
    const isNew = Number(move) !== this.shown

    PARTS.forEach((id) => this.replacePart(id, template.content.getElementById(id), past === "true"))
    document.dispatchEvent(new CustomEvent("turbo:morph"))

    if (isNew) {
      this.shownAt = this.tappedAt || Date.now()
      this.announcerTarget.textContent = caption || ""
      this.stayAwake()
    }
    if (caption) this.captionTarget.textContent = caption
    this.tappedAt = null
    this.shown = Number(move)
    this.hold = Number(hold)
    this.current = past !== "true"
    this.moveValue = this.shown
    this.holdValue = this.hold
    this.behindValue = !this.current

    if (!this.current) return

    this.settle()
    if (release && release !== this.releaseValue && !this.menuOpen) window.location.reload()
  }

  replacePart(id, replacement, past) {
    const part = document.getElementById(id)

    if (part && replacement) {
      Turbo.morphElements(part, replacement)
    } else if (replacement) {
      this.element.querySelector(".stage").append(replacement)
    } else if (part && !past) {
      part.remove()
    }
  }

  settle() {
    this.returning = false
    this.hideBar()
    this.reportSighting()
    this.clearNotifications()
  }

  replay() {
    if (this.sending) return

    this.epoch++
    this.returning = true
    this.hold = 0
    this.sync({ again: 1 })
  }

  skip() {
    this.queue = this.queue.slice(-1)
    this.hold = 0
    this.advance()
  }

  showBar() {
    if (!this.barTarget.hidden) return

    this.captionTarget.textContent = this.captionTarget.dataset.opening ||= this.captionTarget.textContent
    this.barTarget.hidden = false
  }

  hideBar() {
    this.barTarget.hidden = true
    if (this.captionTarget.dataset.opening) this.captionTarget.textContent = this.captionTarget.dataset.opening
  }

  play(event) {
    const card = event.submitter?.querySelector(".playing-card")
    this.submit(event, () => card && this.throwCard(event.target, event.submitter, card))
  }

  bid(event) {
    this.submit(event, () => event.submitter?.classList.add("-sent"))
  }

  async submit(event, preview) {
    event.preventDefault()
    if (this.sending || !this.current) return

    const form = event.target
    const body = new FormData(form, event.submitter)
    const before = ["table-felt", "table-panel"].map((id) => document.getElementById(id).cloneNode(true))
    const flash = document.getElementById("flash-messages")

    this.sending = true
    this.epoch++
    this.queue = []
    clearTimeout(this.timer)
    flash?.replaceChildren()
    preview()
    form.inert = true
    this.hold = 0
    this.tappedAt = Date.now()

    const failure = await this.send(form.action, body)
    this.sending = false
    if (!this.element.isConnected) return

    if (failure) {
      this.tappedAt = null
      before.forEach((part) => this.replacePart(part.id, part, false))
      flash?.replaceChildren(failure)
    }
    this.epoch++
    this.sync()
  }

  async send(url, body) {
    try {
      const response = await fetch(url, { method: "POST", body, headers: { Accept: "application/json" }, signal: AbortSignal.timeout(REQUEST_TIMEOUT) })
      if (response.ok) return
      if (response.status !== 422) throw new Error(`Move failed with ${response.status}`)

      const template = document.createElement("template")
      template.innerHTML = (await response.json()).message
      return template.content
    } catch {
      return this.offlineTarget.content.cloneNode(true)
    }
  }

  throwCard(hand, slot, card) {
    slot.remove()
    const slots = hand.querySelectorAll(".slot")
    hand.style.setProperty("--count", slots.length)
    slots.forEach((remaining, index) => {
      remaining.style.setProperty("--i", index)
      remaining.classList.remove("-playable", "-dim")
    })
    hand.parentElement.querySelector(".turn-flag")?.replaceChildren()
    hand.parentElement.querySelector(".you-strip")?.classList.remove("-active")

    const trick = this.element.querySelector(".trick")
    if (trick.classList.contains("-last")) {
      trick.classList.remove("-last")
      trick.querySelectorAll(":scope > .slot").forEach((place) => {
        place.classList.remove("-filled", "-winner")
        place.querySelector(".place").replaceChildren()
      })
      this.element.querySelector(".won-flash")?.remove()
    }
    trick.querySelector(":scope > .tag")?.remove()

    const place = trick.querySelector(":scope > .slot.-S")
    card.id = card.id.replace("hand-", "trick-")
    place.querySelector(".place").replaceChildren(card)
    place.classList.add("-filled")
  }

  reportSighting() {
    if (document.hidden || this.shown <= this.reported) return

    this.reported = this.shown
    const body = new FormData()
    body.set("move", this.shown)
    fetch(this.sightingUrlValue, { method: "POST", body, keepalive: true, headers: { "X-CSRF-Token": document.querySelector("meta[name='csrf-token']")?.content || "" } })
      .catch(() => { this.reported = 0 })
  }

  async clearNotifications() {
    try {
      const registration = await navigator.serviceWorker?.getRegistration("/")
      const notifications = await registration?.getNotifications({ tag: `game-${this.gameValue}` })
      notifications?.forEach((notification) => notification.close())
    } catch {}
  }

  async stayAwake() {
    clearTimeout(this.sleepTimer)
    if (document.hidden) return

    this.sleepTimer = setTimeout(() => this.letSleep(), AWAKE_FOR)
    if (!navigator.wakeLock || this.askingToStayAwake || (this.wakeLock && !this.wakeLock.released)) return

    this.askingToStayAwake = true
    try {
      const lock = await navigator.wakeLock.request("screen")
      if (this.element.isConnected) {
        this.wakeLock = lock
      } else {
        lock.release()
      }
    } catch {
    } finally {
      this.askingToStayAwake = false
    }
  }

  letSleep() {
    this.wakeLock?.release()
    this.wakeLock = null
  }

  get menuOpen() {
    const menu = document.getElementById("table-menu")
    return menu && !menu.hidden
  }
}
