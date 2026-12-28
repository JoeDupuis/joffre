import { Controller } from "@hotwired/stimulus"
import { Turbo } from "@hotwired/turbo-rails"
import { play } from "sounds"
import { state } from "call"
import { presentsOn } from "gifts/drawing"
import { PARCEL_TIME, sendParcel } from "gifts/parcel"

const PARTS = ["table-topbar", "table-felt", "table-panel", "table-replies", "table-results", "table-menu"]
const AWAY_AFTER = 5000
const AWAKE_FOR = 3 * 60 * 1000
const OPENING_HOLD = 900
const CATCH_UP_EXTRA = 1000
const REQUEST_TIMEOUT = 15000
const LONGEST_RETRY = 15000
const WORRYING_RETRY = 8000
const COLLECT_TIME = 620
const CLEAR_TIME = 240
const THROW_TIME = 300
const FASTEST_THROW = 130

export default class extends Controller {
  static targets = ["bar", "caption", "announcer", "offline"]
  static values = {
    movesUrl: String,
    sightingUrl: String,
    pace: Number,
    release: String,
    game: Number,
    move: Number,
    cleared: Number,
    hold: Number,
    forgetful: Boolean,
    behind: Boolean,
    faces: Array
  }

  connect() {
    this.epoch = 0
    this.queue = []
    this.reported = 0
    this.unsentCleared = 0
    this.sending = false
    this.hiddenAt = document.hidden ? Date.now() : null

    this.listeners = new AbortController()
    const { signal } = this.listeners
    document.addEventListener("turbo:before-stream-render", (event) => this.streamed(event), { signal })
    document.addEventListener("turbo:render", () => this.adopt(), { signal })
    document.addEventListener("visibilitychange", () => this.visibilityChanged(), { signal })
    window.addEventListener("pageshow", (event) => event.persisted && this.sync(), { signal })
    window.addEventListener("online", () => this.sync(), { signal })
    this.element.addEventListener("pointerdown", (event) => this.touched(event), { signal })

    this.streams = ["game-stream", "sightings-stream"].map((id) => document.getElementById(id)).filter(Boolean)
    this.connectionLost = !this.connected
    this.observer = new MutationObserver(() => this.connectionChanged())
    this.streams.forEach((stream) => this.observer.observe(stream, { attributes: true, attributeFilter: ["connected"] }))

    this.loadFaces()
    this.adopt()
  }

  disconnect() {
    this.epoch++
    this.listeners.abort()
    this.observer.disconnect()
    clearTimeout(this.timer)
    clearTimeout(this.barTimer)
    clearTimeout(this.retryTimer)
    clearTimeout(this.sleepTimer)
    this.letSleep()
  }

  adopt() {
    this.epoch++
    this.queue = []
    this.shown = this.moveValue
    this.shownAt = Date.now()
    this.returning = this.behindValue
    this.replaying = false
    this.restoreCollected()
    this.hold = this.openingHold(this.holdValue)
    this.current = !this.behindValue
    this.hideBar()
    this.stayAwake()
    this.report()
    if (this.current) this.settle()
    this.advance()
    this.sync()
  }

  openingHold(hold) {
    return (this.uncollectedTrick ? hold : Math.min(hold, OPENING_HOLD)) + this.catchUpExtra
  }

  loadFaces() {
    this.faces = this.facesValue.map((url) => {
      const image = new Image()
      image.src = url
      return image
    })
  }

  streamed(event) {
    const action = event.target.getAttribute("action")
    if (action !== "refresh" && action !== "seen") return

    event.preventDefault()
    if (action === "refresh") return this.sync()

    this.seenElsewhere(Number(event.target.getAttribute("move")), Number(event.target.getAttribute("cleared")))
  }

  seenElsewhere(move, cleared) {
    if (document.hidden) return
    if (this.replaying) {
      this.missedSighting = true
      return
    }

    const result = this.readingResult
    if (result && cleared >= Number(result.dataset.deal)) {
      result.hidden = true
      this.advance()
    }
    if (move > this.shown) this.sync()
  }

  compareMove({ detail: { move } }) {
    const latest = Math.max(this.shown, ...this.queue.map((table) => Number(table.dataset.move)))
    if (move > latest) this.sync()
  }

  get connected() {
    return this.streams.every((stream) => stream.hasAttribute("connected"))
  }

  connectionChanged() {
    if (!this.connected) {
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

    if (this.hiddenAt && Date.now() - this.hiddenAt > AWAY_AFTER) {
      this.returning = true
      this.replaying = false
    }
    this.hiddenAt = null
    this.shownAt = Date.now()
    this.hold = this.openingHold(this.holdValue)
    this.stayAwake()
    if (this.queue.length === 0) this.advance()
    this.sync()
  }

  async sync(params = { after: this.shown, ...(this.replaying && { again: 1 }) }) {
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
      const tables = Array.from(page.content.children).filter((element) => element instanceof HTMLTemplateElement)
      tables.forEach((table) => { table.deadline = "left" in table.dataset ? Date.now() + Number(table.dataset.left) : null })
      this.queue = "after" in params ? tables.filter((table) => Number(table.dataset.move) >= this.shown) : tables
      if (this.returning && !this.replaying && tables.at(-1)?.dataset.urgent === "true") this.skip()
      this.advance()
    } catch (error) {
      window.problems?.caught(error)
      if (epoch === this.epoch) this.retry(error)
    } finally {
      if (epoch === this.epoch) {
        this.fetching = null
        if (this.stale) this.sync()
      }
    }
  }

  retry(error) {
    this.retryDelay = Math.min((this.retryDelay || 1000) * 2, LONGEST_RETRY)
    if (this.retryDelay === WORRYING_RETRY) window.problems?.report("Table not updating", { message: String(error), steadily: true })
    this.retryTimer = setTimeout(() => this.sync(), this.retryDelay)
  }

  leave() {
    Turbo.visit(window.location.href, { action: "replace" })
  }

  advance() {
    clearTimeout(this.timer)
    if (document.hidden) return

    const next = this.queue[0]
    if (next && (Number(next.dataset.move) === this.shown || next.dataset.seen === "true")) return this.showNext()
    if (!next && !this.uncollectedTrick) return
    if (next && this.returning) this.showBar()

    const wait = this.shownAt + this.hold * this.paceValue - Date.now()
    if (wait > 0) {
      this.timer = setTimeout(() => this.advance(), wait)
      return
    }

    if (this.readingResult) return

    if (this.uncollectedTrick && (this.hold > 0 || !next)) {
      this.collectTrick()
      if (this.current) this.report(this.shown)
      return this.pauseForCollect()
    }

    this.showNext()
  }

  showNext() {
    this.show(this.queue.shift())
    this.advance()
  }

  show(template) {
    const { move, hold, caption, past, release, sound, seen, cleared } = template.dataset
    const isNew = Number(move) !== this.shown
    const jumped = seen === "true" && Number(move) > this.shown + 1
    if (Number(move) > this.shown && !jumped) this.collectTrick()

    PARTS.forEach((id) => this.replacePart(id, template.content.getElementById(id), past === "true"))
    document.dispatchEvent(new CustomEvent("turbo:morph"))
    this.dispatch("clock", { detail: { deadline: template.deadline } })

    if (isNew) {
      if (sound && !this.tappedAt && !jumped) play(sound)
      if (template.content.querySelector("#game-over .column.-us.-win")) play("win")
      this.announcerTarget.textContent = caption || ""
      this.stayAwake()
    }
    if (caption && isNew) this.captionTarget.textContent = caption
    this.shown = Number(move)
    if (!this.replaying) this.keepCleared(Math.max(this.cleared, Number(cleared)))
    this.markCollected()
    if (isNew || (this.uncollectedTrick && this.hold === 0)) {
      this.shownAt = (!this.uncollectedTrick && this.tappedAt) || Date.now()
      this.hold = jumped ? this.openingHold(Number(hold)) : Number(hold) + this.catchUpExtra
    }
    this.tappedAt = null
    this.current = past !== "true"
    this.moveValue = this.shown
    this.holdValue = Number(hold)
    this.behindValue = !this.current
    this.report()

    if (!this.current) return

    this.settle()
    if (release && release !== this.releaseValue && !this.menuOpen && !this.chatting) window.location.reload()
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
    if (this.returning) this.hideBarSoon()
    this.returning = false
    this.replaying = false
    this.clearNotifications()
    if (this.missedSighting) this.sync()
    this.missedSighting = false
  }

  replay() {
    if (this.sending) return

    this.epoch++
    clearTimeout(this.timer)
    this.returning = true
    this.replaying = true
    this.hold = 0
    this.cleared = 0
    this.sync({ again: 1 })
  }

  skip() {
    this.returning = false
    this.hideBar()
    if (this.queue.length === 0) return

    this.queue = this.queue.slice(-1)
    this.hold = 0
    this.advance()
  }

  showBar() {
    clearTimeout(this.barTimer)
    if (!this.barTarget.hidden) return

    this.captionTarget.textContent = this.captionTarget.dataset.opening ||= this.captionTarget.textContent
    this.barTarget.hidden = false
  }

  hideBarSoon() {
    clearTimeout(this.barTimer)
    this.barTimer = setTimeout(() => this.hideBar(), this.hold * this.paceValue)
  }

  touched(event) {
    if (!this.returning && event.target.closest("#table-panel, .trick")) this.hideBar()
  }

  resultRead() {
    this.report(this.shown)
    this.shownAt = Date.now()
    this.hold = this.openingHold(OPENING_HOLD)
    this.advance()
  }

  hideBar() {
    clearTimeout(this.barTimer)
    this.barTarget.hidden = true
    if (this.captionTarget.dataset.opening) this.captionTarget.textContent = this.captionTarget.dataset.opening
  }

  collect(event) {
    this.collectTrick()
    this.report(this.shown)
    if (event.detail === 0) this.element.querySelector(".hand .slot.-playable")?.focus()
    if (!this.sending) this.pauseForCollect()
  }

  pauseForCollect() {
    this.shownAt = Date.now()
    this.hold = this.collectTime
    this.advance()
  }

  collectTrick({ quickly = false } = {}) {
    const trick = this.uncollectedTrick
    if (!trick) return

    this.slideToWinner(trick, quickly)
    play("sweep")
    this.keepCleared(this.shown)
    this.markCollected()
    if (this.forgetfulValue) this.report(this.shown)
  }

  slideToWinner(trick, quickly) {
    const stage = this.element.querySelector(".stage")
    const score = stage.querySelector(`.score-pill .team.-${trick.dataset.takenBy}`)
    const winner = stage.querySelector(`.seat[data-player="${trick.dataset.winner}"] .avatar`)
    if (!score || document.hidden || this.calm) return

    const middle = (element) => this.middleOf(element.getBoundingClientRect())
    const cards = Array.from(trick.querySelectorAll(":scope > .slot .playing-card"))
    const pile = middle(trick)
    const goal = middle(winner || stage.querySelector(".handbar"))
    const layer = document.createElement("div")
    layer.className = "collected-cards"
    layer.ariaHidden = "true"

    const collected = cards.map((card) => {
      const { x, y } = middle(card)
      const width = card.offsetWidth
      const height = card.offsetHeight
      const copy = card.cloneNode(true)
      copy.removeAttribute("id")
      Object.assign(copy.style, { width: `${width}px`, left: `${x - width / 2}px`, top: `${y - height / 2}px` })
      return { card, copy, x, y }
    })

    stage.append(layer)
    const wrapped = presentsOn() && !quickly
    const slides = wrapped ? sendParcel(layer, collected, pile, goal) : collected.map(({ copy, x, y }, index) => {
      layer.append(copy)

      const to = (point) => `translate(${point.x - x}px, ${point.y - y}px)`
      if (quickly) {
        return copy.animate([
          { transform: "none", opacity: 1 },
          { transform: `${to(goal)} rotate(${index * 5 - 20}deg) scale(0.22)`, opacity: 0 }
        ], { duration: CLEAR_TIME, easing: "ease-in", fill: "forwards" }).finished
      }
      return copy.animate([
        { transform: "none", easing: "ease-out" },
        { transform: `${to(pile)} rotate(${index * 5 - 8}deg)`, offset: 0.32, easing: "ease-in" },
        { transform: `${to(goal)} rotate(${index * 5 - 20}deg) scale(0.22)`, opacity: 1, offset: 0.94 },
        { transform: `${to(goal)} scale(0.15)`, opacity: 0 }
      ], { duration: COLLECT_TIME, fill: "forwards" }).finished
    })

    Promise.allSettled(slides).then(() => layer.remove())
    for (const element of [score, winner].filter(Boolean)) {
      element.animate([ { scale: 1 }, { scale: 1.16 }, { scale: 1 } ], { duration: 260, delay: (quickly ? CLEAR_TIME : this.collectTime) * 0.86, easing: "ease-out" })
    }
  }

  get collectTime() {
    return presentsOn() && !this.calm ? PARCEL_TIME : COLLECT_TIME
  }

  get calm() {
    return window.matchMedia("(prefers-reduced-motion: reduce)").matches
  }

  middleOf(box) {
    const stage = this.element.querySelector(".stage")
    const frame = stage.getBoundingClientRect()
    const zoom = frame.width / stage.offsetWidth
    return { x: (box.left + box.width / 2 - frame.left) / zoom, y: (box.top + box.height / 2 - frame.top) / zoom }
  }

  keepCleared(move) {
    this.cleared = move
    this.clearedValue = move
  }

  restoreCollected() {
    this.element.querySelectorAll(".collected-cards, .thrown-card").forEach((layer) => layer.remove())
    this.cleared = this.clearedValue
    this.markCollected()
  }

  markCollected() {
    const collected = this.cleared >= this.shown
    this.element.querySelector(".stage").classList.toggle("-collected", collected)
    const trick = this.element.querySelector(".trick[data-taken-by]")
    if (collected && trick && this.forgetfulValue) {
      this.emptyTrick(trick)
      this.element.querySelector(".replay-button")?.remove()
      this.announcerTarget.textContent = ""
    }
  }

  emptyTrick(trick) {
    trick.querySelector(":scope > .collect")?.remove()
    trick.querySelectorAll(":scope > .slot").forEach((place) => {
      place.classList.remove("-filled", "-winner", "-insulted")
      place.querySelector(".place").replaceChildren()
    })
    this.element.querySelector(".won-flash")?.remove()
  }

  get catchUpExtra() {
    return this.returning ? CATCH_UP_EXTRA : 0
  }

  get readingResult() {
    return this.element.querySelector("#round-result:not([hidden])")
  }

  get uncollectedTrick() {
    return this.cleared >= this.shown ? null : this.element.querySelector(".trick[data-taken-by]")
  }

  play(event) {
    const card = event.submitter?.querySelector(".playing-card")
    this.submit(event, () => card && this.throwCard(event.target, event.submitter, card))
  }

  bid(event) {
    this.submit(event, () => {
      event.submitter?.classList.add("-sent")
      play(event.submitter?.value ? "bid" : "pass", { buzz: true })
    })
  }

  async submit(event, preview) {
    event.preventDefault()
    if (this.sending || !this.current) return

    const form = event.target
    const body = new FormData(form, event.submitter)
    const before = ["table-felt", "table-panel"].map((id) => document.getElementById(id).cloneNode(true))
    const flash = document.getElementById("flash-messages")

    this.returning = false
    this.replaying = false
    this.hideBar()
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
      window.problems?.report("Move refused", { message: `${new URL(url, document.baseURI).pathname}: ${template.content.textContent.trim()}` })
      return template.content
    } catch (error) {
      window.problems?.report("Move not sent", { message: `${new URL(url, document.baseURI).pathname}: ${error}` })
      return this.offlineTarget.content.cloneNode(true)
    }
  }

  throwCard(hand, slot, card) {
    this.element.querySelectorAll(".collected-cards").forEach((layer) => layer.remove())
    this.collectTrick({ quickly: true })
    play("card", { buzz: true })
    const { from, speed } = slot.thrown || { from: card.getBoundingClientRect(), speed: 0 }
    const start = { ...this.middleOf(from), width: card.offsetWidth }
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
      delete trick.dataset.takenBy
      this.emptyTrick(trick)
    }
    trick.querySelector(":scope > .tag")?.remove()

    const place = trick.querySelector(":scope > .slot.-S")
    card.id = card.id.replace("hand-", "trick-")
    place.querySelector(".place").replaceChildren(card)
    place.classList.add("-filled")
    this.flyCard(card, start, speed)
  }

  flyCard(card, start, speed) {
    if (this.calm) return

    card.getAnimations().forEach((animation) => animation.finish())
    const { x, y } = this.middleOf(card.getBoundingClientRect())
    const width = card.offsetWidth
    const height = card.offsetHeight
    const away = { x: start.x - x, y: start.y - y }
    const time = speed > 0 ? Math.hypot(away.x, away.y) / speed : THROW_TIME
    const duration = Math.max(FASTEST_THROW, Math.min(THROW_TIME, time))
    const tilt = getComputedStyle(card.closest(".slot")).rotate.replace("none", "0deg")

    const layer = document.createElement("div")
    layer.className = "thrown-card"
    layer.ariaHidden = "true"
    const copy = card.cloneNode(true)
    copy.removeAttribute("id")
    Object.assign(copy.style, { width: `${width}px`, left: `${x - width / 2}px`, top: `${y - height / 2}px` })
    layer.append(copy)
    this.element.querySelector(".stage").append(layer)

    card.animate({ opacity: [0, 0] }, { duration })
    copy.animate([
      { transform: `translate(${away.x}px, ${away.y}px) scale(${start.width / width})` },
      { transform: `rotate(${tilt})` }
    ], { duration, easing: "cubic-bezier(0.2, 0.7, 0.3, 1)", fill: "forwards" }).finished.catch(() => {}).then(() => layer.remove())
  }

  async report(cleared = 0) {
    this.unsentCleared = Math.max(this.unsentCleared, cleared)
    if (document.hidden || (this.shown <= this.reported && !cleared)) return

    this.reported = Math.max(this.reported, this.shown)
    const body = new FormData()
    body.set("move", this.shown)
    const sent = this.unsentCleared
    body.set("cleared", sent)
    try {
      const response = await fetch(this.sightingUrlValue, { method: "POST", body, keepalive: true, headers: { "X-CSRF-Token": document.querySelector("meta[name='csrf-token']")?.content || "" } })
      if (!response.ok) throw new Error(`Sighting failed with ${response.status}`)
      if (this.unsentCleared === sent) this.unsentCleared = 0
    } catch {
      this.reported = 0
    }
  }

  async clearNotifications() {
    window.joffreAlerts?.seen(`game-${this.gameValue}`)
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

  get chatting() {
    return state().inCall || this.element.querySelector(".stage").inert || Boolean(this.element.querySelector(".chat .field")?.value.trim())
  }

  get menuOpen() {
    const menu = document.getElementById("table-menu")
    return menu && !menu.hidden
  }
}
